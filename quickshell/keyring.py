#!/usr/bin/env python3
"""The keyring's password prompt, shown by the shell instead of gcr-prompter.

gnome-keyring asks whoever owns org.gnome.keyring.SystemPrompter on the session
bus to put its questions to the user. This takes that name, so the stock GTK
dialog is never started, and passes each question on to Auth.qml:

  stdout  one JSON object per line: {"ask": "password" | "confirm", ...texts}
          or {"close": true} when the question has gone
  stdin   one JSON object per line: {"answer": "<password>", "choice": bool},
          {"ok": true, "choice": bool} or {"cancel": true}

Gcr does the encrypted exchange with the keyring daemon; the password only
passes through the pipe from the shell.
"""
import ctypes
import json
import sys

import gi

gi.require_version("Gcr", "4")
from gi.repository import Gcr, Gio, GLib, GObject  # noqa: E402

NAME = "org.gnome.keyring.SystemPrompter"

TEXTS = ("title", "message", "description", "warning", "choice-label",
         "continue-label", "cancel-label", "caller-window")
FLAGS = ("password-new", "choice-chosen")

current = None   # the prompt that waits for an answer
prompts = {}     # the open prompts by their address, for the calls that come in from C

gobject = ctypes.CDLL("libgobject-2.0.so.0")
gio = ctypes.CDLL("libgio-2.0.so.0")
gobject.g_type_from_name.restype = ctypes.c_size_t
gobject.g_type_class_ref.restype = ctypes.c_void_p
gobject.g_type_class_ref.argtypes = [ctypes.c_size_t]
gobject.g_type_interface_peek.restype = ctypes.c_void_p
gobject.g_type_interface_peek.argtypes = [ctypes.c_void_p, ctypes.c_size_t]
gobject.g_object_unref.argtypes = [ctypes.c_void_p]
gio.g_task_new.restype = ctypes.c_void_p
gio.g_task_new.argtypes = [ctypes.c_void_p] * 4
gio.g_task_return_boolean.argtypes = [ctypes.c_void_p, ctypes.c_int]
ctypes.pythonapi.PyCapsule_GetPointer.restype = ctypes.c_void_p
ctypes.pythonapi.PyCapsule_GetPointer.argtypes = [ctypes.py_object, ctypes.c_char_p]


def pointer_of(thing):
    return ctypes.pythonapi.PyCapsule_GetPointer(thing.__gpointer__, None)


def say(**what):
    sys.stdout.write(json.dumps(what) + "\n")
    sys.stdout.flush()


class Prompt(GObject.Object, Gcr.Prompt):
    __gproperties__ = {
        **{name: (str, name, name, None, GObject.ParamFlags.READWRITE) for name in TEXTS},
        **{name: (bool, name, name, False, GObject.ParamFlags.READWRITE) for name in FLAGS},
        "password-strength": (int, "password-strength", "password-strength",
                              0, GLib.MAXINT, 0, GObject.ParamFlags.READABLE),
    }

    def __init__(self, **properties):
        super().__init__()
        self.values = {}
        self.waiting = None
        self.pointer = pointer_of(self)
        prompts[self.pointer] = self
        self.answer = None
        self.confirmed = False
        for name, value in properties.items():
            self.set_property(name, value)

    def do_get_property(self, spec):
        if spec.name == "password-strength":
            return 0
        return self.values.get(spec.name, False if spec.name in FLAGS else None)

    def do_set_property(self, spec, value):
        self.values[spec.name] = value

    def ask(self, kind, cancellable, callback, data):
        global current
        self.waiting = (cancellable, callback, data)
        self.answer = None
        self.confirmed = False
        current = self
        texts = {name.split("-")[0]: self.values.get(name) or "" for name in TEXTS[:-1]}
        say(ask=kind, new=bool(self.values.get("password-new")),
            chosen=bool(self.values.get("choice-chosen")), **texts)

    def reply(self, answer=None, confirmed=False, choice=None):
        global current
        if self.waiting is None:
            return
        if choice is not None:
            self.set_property("choice-chosen", bool(choice))   # set this way, the caller hears of it
        # the keyring reads the password where it lies, so it is kept until the next question
        self.answer = None if answer is None else ctypes.create_string_buffer(answer.encode())
        self.confirmed = confirmed
        (cancellable, callback, data), self.waiting = self.waiting, None
        if current is self:
            current = None
        task = gio.g_task_new(self.pointer, cancellable, callback, data)
        gio.g_task_return_boolean(task, True)
        gobject.g_object_unref(task)

    def do_prompt_close(self):
        self.reply()
        prompts.pop(self.pointer, None)
        say(close=True)


# The four calls that ask and collect the answer are written against the C
# interface: through PyGObject the caller's callback loses its data and the
# returned password its storage, and the keyring's side crashes on both.
ASK = ctypes.CFUNCTYPE(None, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p)
PASSWORD = ctypes.CFUNCTYPE(ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p)
CONFIRMED = ctypes.CFUNCTYPE(ctypes.c_int, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p)


class Calls(ctypes.Structure):
    _fields_ = [("type", ctypes.c_size_t), ("instance_type", ctypes.c_size_t),
                ("password_async", ASK), ("password_finish", PASSWORD),
                ("confirm_async", ASK), ("confirm_finish", CONFIRMED),
                ("close", ctypes.c_void_p)]


@ASK
def password_async(prompt, cancellable, callback, data):
    prompts[prompt].ask("password", cancellable, callback, data)


@PASSWORD
def password_finish(prompt, result, error):
    answer = prompts[prompt].answer
    return ctypes.addressof(answer) if answer is not None else None


@ASK
def confirm_async(prompt, cancellable, callback, data):
    prompts[prompt].ask("confirm", cancellable, callback, data)


@CONFIRMED
def confirm_finish(prompt, result, error):
    return int(Gcr.PromptReply.CONTINUE if prompts[prompt].confirmed else Gcr.PromptReply.CANCEL)


def wire():
    kind = gobject.g_type_class_ref(gobject.g_type_from_name(Prompt.__gtype__.name.encode()))
    calls = Calls.from_address(gobject.g_type_interface_peek(kind, gobject.g_type_from_name(b"GcrPrompt")))
    calls.password_async = password_async
    calls.password_finish = password_finish
    calls.confirm_async = confirm_async
    calls.confirm_finish = confirm_finish


def heard(channel, condition):
    if condition & (GLib.IO_HUP | GLib.IO_ERR):
        loop.quit()
        return False
    line = sys.stdin.readline()
    if not line:
        loop.quit()
        return False
    try:
        said = json.loads(line)
    except ValueError:
        return True
    if current is None:
        return True
    if said.get("cancel"):
        current.reply()
    elif "answer" in said:
        current.reply(answer=str(said["answer"]), confirmed=True, choice=said.get("choice"))
    elif said.get("ok"):
        current.reply(confirmed=True, choice=said.get("choice"))
    return True


def acquired(connection, name):
    prompter.register(connection)


def lost(connection, name):
    # another prompter took the name: nothing left to do here
    loop.quit()


wire()
loop = GLib.MainLoop()
prompter = Gcr.SystemPrompter.new(Gcr.SystemPrompterMode.SINGLE, Prompt.__gtype__)
Gio.bus_own_name(Gio.BusType.SESSION, NAME,
                 Gio.BusNameOwnerFlags.ALLOW_REPLACEMENT | Gio.BusNameOwnerFlags.REPLACE,
                 acquired, None, lost)
GLib.io_add_watch(sys.stdin, GLib.PRIORITY_DEFAULT,
                  GLib.IO_IN | GLib.IO_HUP | GLib.IO_ERR, heard)
loop.run()
