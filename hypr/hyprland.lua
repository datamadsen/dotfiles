-- Learn how to configure Hyprland: https://wiki.hypr.land/Configuring/Start/
-- Hyprland reads this Lua file directly (the old hyprlang hyprland.conf was removed).

-- ================================
-- PER-HOST SETTINGS
-- ================================
-- The same config runs on the laptop (defiant) and the desktop (enterprise).
-- Anything that should only apply to one machine is keyed by hostname here
-- and read as `host.<setting>` further down; everything else is shared.

local function hostname()
  local f = io.open("/etc/hostname")
  if f then
    local name = f:read("l")
    f:close()
    if name and name ~= "" then
      return (name:gsub("%s+$", ""))
    end
  end
  return os.getenv("HOSTNAME") or "unknown"
end

local hosts = {
  defiant = {    -- laptop, AMD Radeon 890M (amdgpu)
    nvidia = false,
  },
  enterprise = { -- desktop, NVIDIA
    nvidia = true,
  },
}

local HOST = hostname()
local host = hosts[HOST]
if not host then
  print("hyprland.lua: unknown host '" .. HOST .. "', using shared settings only")
  host = {}
end

-- ================================
-- ENVIRONMENT VARIABLES
-- ================================

-- See https://wiki.hypr.land/Configuring/Basics/Monitors/
-- Change to 1 if on a 1x display (then change scale to 1 in hl.monitor)
-- Change to something like 1.75 for fractional scaling (can work well with 1.66667 monitor scaling)
hl.env("GDK_SCALE", "1.5")

-- Cursor size
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")

-- Force all apps to use Wayland
hl.env("GDK_BACKEND", "wayland")
hl.env("QT_QPA_PLATFORM", "wayland")
hl.env("SDL_VIDEODRIVER", "wayland")
hl.env("MOZ_ENABLE_WAYLAND", "1")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "wayland")
hl.env("OZONE_PLATFORM", "wayland")
hl.env("XDG_SESSION_TYPE", "wayland")

-- Make .desktop files available to the launcher
hl.env("XDG_DATA_DIRS", "/usr/share:/usr/local/share:" .. os.getenv("HOME") .. "/.local/share")

-- Use XCompose file
hl.env("XCOMPOSEFILE", os.getenv("HOME") .. "/.XCompose")

-- NVIDIA environment variables (desktop only). On the AMD laptop these would
-- break VA-API video decoding and GLX in XWayland apps.
if host.nvidia then
  hl.env("NVD_BACKEND", "direct")
  hl.env("LIBVA_DRIVER_NAME", "nvidia")
  hl.env("__GLX_VENDOR_LIBRARY_NAME", "nvidia")
end

-- ================================
-- MONITOR CONFIGURATION
-- ================================

-- Use single default monitor (see all monitors with: hyprctl monitors)
hl.monitor({ output = "eDP-1", mode = "2880x1800@120.00", position = "920x64", scale = 1.50 })
hl.monitor({ output = "DP-3", mode = "5120x2160@120.00", position = "0x0", scale = 1.25 })
-- hl.monitor({ output = "", mode = "5120x2160@120.00", position = "auto", scale = "auto" })

-- ================================
-- XWAYLAND / ECOSYSTEM SETTINGS
-- ================================

hl.config({
  xwayland = {
    force_zero_scaling = true,
  },

  -- Don't show update on first launch
  ecosystem = {
    no_update_news = true,
  },
})

-- ================================
-- AUTOSTART APPLICATIONS
-- ================================

hl.on("hyprland.start", function()
  -- Quickshell is the bar, launcher, notification daemon, lock screen and polkit agent
  hl.exec_cmd("hypridle & quickshell -p ~/dotfiles/quickshell & fcitx5")
  hl.exec_cmd("swaybg -i ~/.config/farv/current/backgrounds/current-background -m fill")
  hl.exec_cmd("farv background random")
  hl.exec_cmd("wl-paste --type text --watch cliphist store")
  hl.exec_cmd("wl-paste --type image --watch cliphist store")
  hl.exec_cmd("~/.config/tmux/btop-tmux.sh")
end)

-- ================================
-- LOOK AND FEEL
-- ================================

-- https://wiki.hypr.land/Configuring/Basics/Variables/
hl.config({
  general = {
    gaps_in = 0,
    gaps_out = 0,

    border_size = 2,

    col = {
      active_border = { colors = { "rgba(33ccffee)", "rgba(00ff99ee)" }, angle = 45 },
      inactive_border = "rgba(595959aa)",
    },

    -- Set to true to enable resizing windows by clicking and dragging on borders and gaps
    resize_on_border = false,

    -- Please see https://wiki.hypr.land/Configuring/Extra/Tearing/ before you turn this on
    allow_tearing = true, -- only takes effect for windows with the "immediate" rule (see cs2 rule below)

    layout = "dwindle",
  },

  decoration = {
    rounding = 0,

    shadow = {
      enabled = true,
      range = 2,
      render_power = 3,
      color = "rgba(1a1a1aee)",
    },

    blur = {
      enabled = true,
      size = 5,
      passes = 3, -- strong enough that what is behind a panel reads as out of focus

      vibrancy = 0.1696,
      special = true, -- blur what is behind the scratch workspace
    },

    dim_special = 0.5, -- and darken it (0 = none, 1 = black)
  },

  animations = {
    enabled = true,
  },

  -- See https://wiki.hypr.land/Configuring/Layouts/Dwindle-Layout/ for more
  dwindle = {
    preserve_split = true, -- You probably want this
    force_split = 2, -- Always split on the right
  },

  -- See https://wiki.hypr.land/Configuring/Layouts/Master-Layout/ for more
  master = {
    new_status = "master",
  },

  misc = {
    disable_hyprland_logo = true,
    disable_splash_rendering = true,
    key_press_enables_dpms = true,   -- a key press wakes a dpms-off display (e.g. typing the lock password after resume)
    mouse_move_enables_dpms = true,
  },

  render = {
    -- 2 = direct scanout only for fullscreen windows with content type "game".
    -- Skips the compositor copy for games (less GPU work, one frame less latency).
    direct_scanout = 2,
  },
})

-- Animation curves and animations
-- https://wiki.hypr.land/Configuring/Advanced-and-Cool/Animations/
hl.curve("easeOutQuint",   { type = "bezier", points = { { 0.23, 1 },    { 0.32, 1 } } })
hl.curve("easeInOutCubic", { type = "bezier", points = { { 0.65, 0.05 }, { 0.36, 1 } } })
hl.curve("linear",         { type = "bezier", points = { { 0, 0 },       { 1, 1 } } })
hl.curve("almostLinear",   { type = "bezier", points = { { 0.5, 0.5 },   { 0.75, 1 } } })
hl.curve("quick",          { type = "bezier", points = { { 0.15, 0 },    { 0.1, 1 } } })

hl.animation({ leaf = "global",        enabled = true,  speed = 10,   bezier = "default" })
hl.animation({ leaf = "border",        enabled = true,  speed = 5.39, bezier = "easeOutQuint" })
hl.animation({ leaf = "windows",       enabled = true,  speed = 4.79, bezier = "easeOutQuint" })
hl.animation({ leaf = "windowsIn",     enabled = true,  speed = 4.1,  bezier = "easeOutQuint", style = "popin 87%" })
hl.animation({ leaf = "windowsOut",    enabled = true,  speed = 1.49, bezier = "linear",       style = "popin 87%" })
hl.animation({ leaf = "fadeIn",        enabled = true,  speed = 1.73, bezier = "almostLinear" })
hl.animation({ leaf = "fadeOut",       enabled = true,  speed = 1.46, bezier = "almostLinear" })
hl.animation({ leaf = "fade",          enabled = true,  speed = 3.03, bezier = "quick" })
hl.animation({ leaf = "layers",        enabled = true,  speed = 3.81, bezier = "easeOutQuint" })
hl.animation({ leaf = "layersIn",      enabled = true,  speed = 4,    bezier = "easeOutQuint", style = "fade" })
hl.animation({ leaf = "layersOut",     enabled = true,  speed = 1.5,  bezier = "linear",       style = "fade" })
hl.animation({ leaf = "fadeLayersIn",  enabled = true,  speed = 1.79, bezier = "almostLinear" })
hl.animation({ leaf = "fadeLayersOut", enabled = true,  speed = 1.39, bezier = "almostLinear" })
hl.animation({ leaf = "workspaces",    enabled = false })
-- The scratch workspace inherits from "workspaces", so give it its own animation:
-- slide down from the top edge when it opens, and back up when it closes.
-- ("slidevert" alone comes from the bottom; "top"/"bottom" name the edge the
-- workspace starts from when sliding in, or the edge it heads away from when sliding out.)
hl.animation({ leaf = "specialWorkspace",    enabled = true, speed = 4, bezier = "easeOutQuint", style = "slidevert top" })
hl.animation({ leaf = "specialWorkspaceIn",  enabled = true, speed = 4, bezier = "easeOutQuint", style = "slidevert top" })
hl.animation({ leaf = "specialWorkspaceOut", enabled = true, speed = 4, bezier = "easeOutQuint", style = "slidevert bottom" })

-- ================================
-- INPUT CONFIGURATION
-- ================================

hl.config({
  input = {
    kb_layout = "us",
    kb_variant = "altgr-intl",
    kb_model = "",
    kb_options = "",
    kb_rules = "",

    follow_mouse = 1,

    sensitivity = 0.2, -- -1.0 - 1.0, 0 means no modification.
    -- accel_profile = "flat",
    scroll_method = "2fg",

    repeat_rate = 40,
    repeat_delay = 600,

    touchpad = {
      natural_scroll = true,
      clickfinger_behavior = true,
      disable_while_typing = true,
      -- Control the speed of your scrolling
      scroll_factor = 0.4,
      drag_lock = 2,
    },
  },
})

-- ================================
-- GESTURES
-- ================================

-- Three fingers sideways go to the next workspace, the picture following the
-- fingers. On a workspace laid out in columns ("scrolling") they go along the
-- columns first, one per swipe, and on to the next workspace only from the
-- last column. Hyprland's own workspace swipe cannot be asked to wait for
-- that, so the gesture is changed for the other whenever the workspace is.
local function column_swipe()
  local travel = 0
  return {
    start  = function() travel = 0 end,
    update = function(e) travel = travel + e.delta.x end,
    finish = function(e)
      if e.cancelled or math.abs(travel) < 60 then return end -- too short, ignore
      -- fingers to the left bring on what is to the right
      local right = travel < 0
      local win, ws = hl.get_active_window(), hl.get_active_workspace()
      local further = false
      if win and ws and not win.floating then
        for _, other in ipairs(ws:get_windows()) do
          if not other.floating
            and ((right and other.at.x > win.at.x + 5) or (not right and other.at.x < win.at.x - 5)) then
            further = true
          end
        end
      end
      if further then
        hl.dispatch(hl.dsp.focus({ direction = right and "right" or "left" }))
      else
        hl.dispatch(hl.dsp.focus({ workspace = right and "r+1" or "r-1" }))
      end
    end,
  }
end

local swipe_is_columns = nil
-- (global: the bar calls it when it changes a workspace's layout)
function arrange_swipe()
  local ws = hl.get_active_workspace()
  local columns = ws ~= nil and ws.tiled_layout == "scrolling"
  if columns == swipe_is_columns then return end
  if swipe_is_columns ~= nil then
    hl.gesture({ fingers = 3, direction = "horizontal", action = "unset" })
  end
  swipe_is_columns = columns
  hl.gesture({ fingers = 3, direction = "horizontal", action = columns and column_swipe() or "workspace" })
end
arrange_swipe()
hl.on("workspace.active", arrange_swipe)
hl.on("monitor.focused", arrange_swipe)
hl.gesture({ fingers = 3, direction = "down", mods = "ALT", action = "close" })
-- Scratch (special) workspace: three-finger swipe down pulls it in, swipe up
-- puts it away. Lua callbacks instead of the native "special" action because
-- that one toggles no matter which way you swipe.
local SCRATCH = "scratch"

local function scratch_visible()
  local ws = hl.get_active_special_workspace()
  return ws ~= nil and (ws.name == "special:" .. SCRATCH or ws.name == SCRATCH)
end

-- QUICKSHELL: the bar, its panels, the Alt-Tab switcher, the workspace
-- overview, the launcher and the lock screen live in ~/dotfiles/quickshell
-- and are driven over IPC.
local QS = "quickshell ipc -p ~/dotfiles/quickshell call "

-- Keys for the bar's layout panel (hover the window title). The panel enters
-- this submap when it shows and leaves it when it goes, so the keys are only
-- taken from the window while the panel is there. Escape is the way out
-- should the bar ever go without saying so.
hl.define_submap("arrange", function()
  hl.bind("F",             hl.dsp.exec_cmd(QS .. "layout flip"))    -- mirror the arrangement
  hl.bind("R",             hl.dsp.exec_cmd(QS .. "layout cycle"))   -- every window one place on
  hl.bind("S",             hl.dsp.exec_cmd(QS .. "swap toggle"))    -- swap mode; the panel steps aside
  hl.bind("SHIFT + slash", hl.dsp.exec_cmd(QS .. "layout keys"))    -- "?": list the keys
  -- "-" and "+" (the key with "=", shifted or not): the column narrower or wider, where there are columns
  local function column(change)
    return function()
      local ws = hl.get_active_workspace()
      if ws and ws.tiled_layout == "scrolling" then
        hl.dispatch(hl.dsp.layout("colresize " .. change))
      end
    end
  end
  hl.bind("minus",         column("-conf"))
  hl.bind("equal",         column("+conf"))
  hl.bind("SHIFT + equal", column("+conf"))
  hl.bind("C",             function() float_arrange("cascade") end) -- floating windows overlapping in steps
  hl.bind("G",             function() float_arrange("grid") end)    -- or side by side
  for i, key in ipairs({ "tiles", "main", "top", "centre", "columns", "single", "float" }) do
    hl.bind(tostring(i),   hl.dsp.exec_cmd(QS .. "layout set " .. key))  -- the arrangements, as numbered in the panel
  end
  hl.bind("SUPER + bracketright", hl.dsp.exec_cmd(QS .. "layout panel")) -- the key that opened it closes it too
  hl.bind("Escape", function()                                      -- closes a panel that was opened to stay
    hl.exec_cmd(QS .. "layout close")
    hl.dispatch(hl.dsp.submap("reset"))
  end)
end)

local function overview_open()
  for _, layer in ipairs(hl.get_layers()) do
    if layer.namespace == "quickshell:overview" then return true end
  end
  return false
end

local function scratch_gesture(direction, want_visible)
  local travel = 0
  hl.gesture({
    fingers = 3,
    direction = direction,
    action = {
      start  = function() travel = 0 end,
      update = function(e) travel = travel + e.delta.y end,
      finish = function(e)
        if e.cancelled or math.abs(travel) < 60 then return end -- too short, ignore
        if direction == "down" and overview_open() then  -- swipe down closes the overview
          hl.exec_cmd(QS .. "overview close")
        elseif scratch_visible() ~= want_visible then
          hl.dispatch(hl.dsp.workspace.toggle_special(SCRATCH))
        elseif direction == "up" then  -- nothing to put away, so swipe up opens the overview
          hl.exec_cmd(QS .. "overview open")
        end
      end,
    },
  })
end

scratch_gesture("down", true)
scratch_gesture("up", false)
hl.gesture({ fingers = 3, direction = "up", mods = "SUPER", scale = 1.5, action = "fullscreen" })

-- Four fingers spread apart push the windows aside to show the desktop
-- (quickshell/ShowDesktop.qml); pinched together they come back.
local function desktop_gesture(direction, what)
  hl.gesture({
    fingers = 4,
    direction = direction,
    action = {
      start  = function() end,
      update = function() end,
      finish = function(e)
        if not e.cancelled then hl.exec_cmd(QS .. "desktop " .. what) end
      end,
    },
  })
end
-- Hyprland names the two the other way round from what the fingers do:
-- its "pinchin" is the fingers moving apart
desktop_gesture("pinchin", "open")
desktop_gesture("pinchout", "close")

-- QUICKSHELL TRIAL: Alt-Tab. Hyprland sees the keys and tells the switcher
-- what to do; letting go of Alt picks the highlighted window.
-- Each message is a process of its own, and on a quick tap the second can
-- reach the switcher before the first (a commit before its step would leave
-- the switcher open): they are numbered, and the switcher takes them in order.
local switching = false
local sent = 0
local function tell(what)
  sent = sent + 1
  hl.exec_cmd(QS .. "switcher act " .. what .. " " .. sent)
end
-- Alt+Q closes the highlighted window and leaves the switcher open. keyd
-- turns Alt+Q into Super+Q on the laptop and lets go of Alt for as long as it
-- sends that (/etc/keyd: q = M-q in the alt layer). So an Alt key going up
-- does not pick the window at once: it waits a moment for a Super+Q, which
-- then means "close this one" (switcher_quit, in the Super+Q bind below).
local picking = 0 -- counts what was asked, so that a pick overtaken by something newer is dropped
-- without keyd Alt+Q arrives as itself; the key is only taken while switching
local quit_key = hl.bind("ALT + Q", function() switcher_quit() end)
quit_key:set_enabled(false)
local function set_switching(on)
  switching = on
  quit_key:set_enabled(on)
end
local function switch(step)
  return function()
    set_switching(true)
    picking = picking + 1
    tell(step)
  end
end
local function switch_end(how)
  return function()
    if not switching then return end
    picking = picking + 1
    if how == "commit" then
      local mine = picking
      hl.timer(function()
        if switching and mine == picking then
          set_switching(false)
          tell("commit")
        end
      end, { timeout = 50, type = "oneshot" })
    else
      set_switching(false)
      tell(how)
    end
  end
end
-- (global: the Super+Q bind asks) true if the key was the switcher's
function switcher_quit()
  if not switching then return false end
  picking = picking + 1
  tell("quit")
  return true
end
-- The release bind below does not fire when Alt comes up while Tab is still
-- down (a quick tap, the fingers rolling off), so the raw key events are
-- watched as well: an Alt key going up while switching picks the window.
-- (the event gives the xkb keycode, a time and 1 for down or 0 for up; 64 and
-- 108 are the Alt keys)
local pick = switch_end("commit")
hl.on("input.keyboard.key", function(code, _, down)
  if down == 0 and (code == 64 or code == 108) then pick() end
end)
hl.bind("ALT + Tab",         switch("next"))
hl.bind("ALT + SHIFT + Tab", switch("prev"))
-- transparent: without it, the Tab bind firing first shadows this release bind
hl.bind("ALT + Alt_L",       switch_end("commit"), { release = true, transparent = true, ignore_mods = true })
hl.bind("ALT + Escape",      switch_end("cancel"))

-- Alt held for a moment: the bar numbers its workspaces, as Alt + a number
-- counts them (see the binds further down). A quick Alt + key is over before
-- the numbers would show. (64 and 108 are the Alt keys, as above)
local alt_held, numbered = 0, false
hl.on("input.keyboard.key", function(code, _, down)
  if code ~= 64 and code ~= 108 then return end
  alt_held = alt_held + 1
  local mine = alt_held
  if down == 1 then
    hl.timer(function()
      if mine == alt_held and not numbered then
        numbered = true
        hl.exec_cmd(QS .. "numbers on")
      end
    end, { timeout = 300, type = "oneshot" })
  elseif numbered then
    numbered = false
    hl.exec_cmd(QS .. "numbers off")
  end
end)

-- Super-Tab: through the workspaces, most recently used first, in a row of
-- live miniatures laid out in that order (WorkspaceSwitcher.qml). Each Tab
-- moves one workspace on (with Shift: back); letting go of Super goes to the
-- one framed, Escape stays put.
local peeking = false
local function peek(step)
  return function()
    peeking = true
    hl.exec_cmd(QS .. "workspaces " .. step)
  end
end
local function peek_end(how, otherwise)
  return function()
    if peeking then
      peeking = false
      hl.exec_cmd(QS .. "workspaces " .. how)
    elseif otherwise then
      hl.exec_cmd(otherwise)
    end
  end
end
-- as with Alt-Tab: the release bind below does not fire when Super comes up
-- while Tab is still down, so the raw key events are watched as well
-- (133 and 134 are the Super keys)
hl.on("input.keyboard.key", function(code, _, down)
  if peeking and down == 0 and (code == 133 or code == 134) then
    peeking = false
    hl.exec_cmd(QS .. "workspaces commit")
  end
end)
hl.bind("SUPER + Tab",         peek("next"))
hl.bind("SUPER + SHIFT + Tab", peek("prev"))
hl.bind("SUPER + Super_L",     peek_end("commit"), { release = true, transparent = true, ignore_mods = true })

-- the Quickshell panels animate themselves
hl.layer_rule({ name = "quickshell-panels", match = { namespace = "^quickshell:" }, no_anim = true })
-- what is behind the launcher and the theme gallery goes out of focus
hl.layer_rule({ name = "quickshell-blur", match = { namespace = "^quickshell:(launcher|themes|wallpapers|store|clipboard|emoji|auth)$" }, blur = true })

-- ================================
-- WINDOW RULES
-- ================================

-- See https://wiki.hypr.land/Configuring/Basics/Window-Rules/ for more
hl.window_rule({
  name = "windowrule-1",
  match = { class = ".*" },
  suppress_event = "maximize",
  opacity = "1 1",
})

-- satty (print screen editor) should have room.
hl.window_rule({
  name = "windowrule-2",
  match = { title = "(satty)" },
  size = { "(monitor_w*0.8)", "(monitor_h*0.8)" },
  center = true,
})

-- Force chromium into a tile to deal with --app bug
hl.window_rule({
  name = "windowrule-3",
  match = { class = "^(Chromium|brave-browser)$" },
  tile = true,
})

-- Floating windows
hl.window_rule({
  name = "windowrule-4",
  match = { tag = "floating-window" },
  float = true,
  center = true,
  size = { 800, 600 },
})

hl.window_rule({
  name = "windowrule-5",
  match = { class = "(blueberry.py|Impala|Wiremix|org.gnome.NautilusPreviewer|com.gabm.satty|^TUI\\.float$)" },
  tag = "+floating-window",
})

hl.window_rule({
  name = "windowrule-6",
  match = {
    class = "(xdg-desktop-portal-gtk|sublime_text|DesktopEditors|org.gnome.Nautilus)",
    title = "^(Open.*Files?|Open [Ff]older.*|Save.*Files?|Save.*As|Save|All Files)",
  },
  tag = "+floating-window",
})

-- Float Steam, fullscreen RetroArch
hl.window_rule({
  name = "windowrule-8",
  match = { class = "^(steam)$" },
  float = true,
})

hl.window_rule({
  name = "windowrule-9",
  match = { class = "^(com.libretro.RetroArch)$" },
  fullscreen = true,
})

-- Counter-Strike 2: mark as game (enables direct scanout) and allow tearing
hl.window_rule({
  name = "windowrule-cs2",
  match = { class = "^(cs2)$" },
  content = "game",
  immediate = true,
})

-- Just a dash of opacity on browsers (everything else is opaque via windowrule-1),
-- undone again for video sites below.
hl.window_rule({
  name = "windowrule-10",
  match = { class = "^(Chromium|chromium|brave-browser|google-chrome|google-chrome-unstable)$" },
  opacity = "1 0.97",
})

hl.window_rule({
  name = "windowrule-11",
  match = { title = ".*- YouTube$" },
  opacity = "1 1",
})

hl.window_rule({
  name = "windowrule-12",
  match = { title = ".*Netflix$" },
  opacity = "1 1",
})

hl.window_rule({
  name = "windowrule-13",
  match = { title = ".*Prime.*$" },
  opacity = "1 1",
})

-- Plex (the Brave --app window from arch/applications/Plex.desktop) lives on
-- its own workspace. Workspaces are in the bar only while they exist, so it shows
-- up there (with a Plex icon) while Plex is open.
hl.window_rule({
  name = "plex-workspace",
  match = { class = "^brave-plex\\.tail974f0d\\.ts\\.net__.*" },
  workspace = "6",
  opacity = "1 1",
})

-- YouTube (the Brave --app window from the YouTube launcher entry) likewise,
-- on workspace 7.
hl.window_rule({
  name = "youtube-workspace",
  match = { class = "^brave-(www\\.)?youtube\\.com__.*" },
  workspace = "7",
  opacity = "1 1",
})

-- Spotify likewise, on workspace 8.
hl.window_rule({
  name = "spotify-workspace",
  match = { class = "^[Ss]potify$" },
  workspace = "8",
  opacity = "1 1",
})

-- Chat lives on workspace 5: Signal and Messenger (the Brave --app window
-- from arch/applications/Messenger.desktop).
hl.window_rule({
  name = "chat-workspace",
  match = { class = "^([Ss]ignal|Messenger|brave-www\\.facebook\\.com__messages.*)$" },
  workspace = "5",
})

-- Mail lives on workspace 4: the Fastmail app, or the Brave --app window from
-- arch/applications/Fastmail.desktop. Opened from anywhere, it goes there
-- and takes you along.
hl.window_rule({
  name = "mail-workspace",
  match = { class = "^(com\\.fastmail\\.Fastmail|brave-app\\.fastmail\\.com__.*)$" },
  workspace = "4",
})

-- Claude desktop has workspace 9 to itself.
hl.window_rule({
  name = "claude-workspace",
  match = { class = "^com\\.anthropic\\.Claude$" },
  workspace = "9",
})

-- Google Drive: a Brave with its own profile and tabs (arch/applications/
-- Drive.desktop), so documents open beside Drive. It lives on workspace 11:
-- past the ones with an Alt key, so it is reached with Super+D, the launcher or the bar.
hl.window_rule({
  name = "drive-workspace",
  match = { class = "^drive$" },
  workspace = "11",
  opacity = "1 1",
})

-- Small TUI info panels (battery info from the power menu, etc.)
hl.window_rule({
  name = "windowrule-tui-info",
  match = { class = "^(TUI\\.float\\.info)$" },
  float = true,
  center = true,
  size = { 900, 520 },
})

-- Large TUI floating windows (btop, etc.)
hl.window_rule({
  name = "windowrule-16",
  match = { class = "^(TUI\\.float\\.large)$" },
  float = true,
  center = true,
  size = { 1400, 900 },
})

-- Fix some dragging issues with XWayland
hl.window_rule({
  name = "windowrule-17",
  match = {
    class = "^$",
    title = "^$",
    xwayland = true,
    float = true,
    fullscreen = false,
    pin = false,
  },
  no_focus = true,
})

-- Scroll faster in the terminal
hl.window_rule({
  name = "windowrule-18",
  match = { class = "^(Alacritty|com\\.mitchellh\\.ghostty)$" },
  scroll_touchpad = 1.5,
})

-- ================================
-- WORKSPACE AUTO-START
-- ================================

-- Launch an app when a workspace is created empty (e.g. by switching to it).
-- Replaces the deprecated `on_created_empty` workspace rule. The exec rule
-- pins the new window to that workspace, like the old rule did.
local workspace_autostart = {
  ["1"] = "ghostty",
  ["2"] = "brave",
  ["4"] = "fastmail",
  ["5"] = "signal-desktop",
  ["9"] = "claude-desktop",
}

hl.on("workspace.created", function(ws)
  if not ws.is_empty then return end
  local cmd = workspace_autostart[ws.name]
  if cmd then
    hl.exec_cmd(cmd, { workspace = ws.name })
  end
end)
-- No border on a tiled window when it is the only one on its workspace
-- (w[tv1] = one tiled, visible window). Floating windows keep their border.
hl.window_rule({
  name = "no-border-when-only",
  match = { float = false, workspace = "w[tv1]" },
  border_size = 0,
})

-- ================================
-- APPLICATION VARIABLES
-- ================================

local terminal = "ghostty"
local browser = "brave --new-window --ozone-platform=wayland"

-- ================================
-- KEYBINDINGS - APPLICATIONS
-- ================================

hl.bind("SUPER + Return", hl.dsp.exec_cmd(terminal))
hl.bind("SUPER + E", hl.dsp.exec_cmd("nautilus --new-window"))
hl.bind("SUPER + N", hl.dsp.exec_cmd(terminal .. " -e nvim"))
hl.bind("SUPER + T", hl.dsp.exec_cmd("ghostty --command=~/.config/tmux/btop-tmux.sh --class=TUI.float.large"))

hl.bind("SUPER + slash", hl.dsp.exec_cmd("1password"))
hl.bind("SUPER + SHIFT + B", hl.dsp.exec_cmd(browser)) -- a new browser window, here

-- Letter keys that go to a place: the workspace an app has as its home,
-- whatever else is open and wherever it is in the bar. The app is started
-- when it is not there (an empty workspace that is new starts its own, see
-- the auto-start above). A second press while it starts does not start another.
-- The third entry is the app's launcher entry (its .desktop name): started
-- from the launcher, an app with a home goes there as well (launch_place below).
local places = {
  C = { "1", "ghostty", "com.mitchellh.ghostty" },   -- console
  B = { "2", "brave", "brave-browser" },
  I = { "4", "fastmail", "com.fastmail.Fastmail" },  -- inbox
  G = { "5", "signal-desktop", "signal" },
  K = { "6", "gtk-launch Plex", "Plex" },            -- (L locks the screen)
  Y = { "7", "gtk-launch YouTube", "YouTube" },
  M = { "8", "spotify", "spotify" },                 -- music
  X = { "9", "claude-desktop", "com.anthropic.Claude" },
  D = { "11", "gtk-launch Drive", "Drive" },
}
local starting = {}
-- Go to a home workspace and start its app there. From a key (always = false)
-- only when the workspace is empty; from the launcher (always = true), which
-- asks only when the app has no window, also beside whatever else is there.
local function go_place(name, start, always)
  local there = hl.get_workspace(name)
  hl.dispatch(hl.dsp.focus({ workspace = name }))
  local wanted
  if there then
    wanted = always or there.is_empty
  else
    wanted = not workspace_autostart[name]   -- new and empty: the auto-start has it
  end
  if wanted and not starting[name] then
    starting[name] = true
    hl.timer(function() starting[name] = nil end, { timeout = 5000, type = "oneshot" })
    hl.exec_cmd(start, { workspace = name })
  end
end
local by_entry = {}
for key, place in pairs(places) do
  local name, start = place[1], place[2]
  by_entry[place[3]] = place
  hl.bind("SUPER + " .. key, function() go_place(name, start, false) end)
end

-- For the launcher (hyprctl eval): start the app of this launcher entry at its home.
function launch_place(entry)
  local place = by_entry[entry]
  if place then go_place(place[1], place[2], true) end
end

-- The launcher reads which entries have a home from this file.
do
  local dir = os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")
  local file = io.open(dir .. "/hypr-places", "w")
  if file then
    for entry in pairs(by_entry) do file:write(entry, "\n") end
    file:close()
  end
end

-- ================================
-- KEYBINDINGS - MEDIA CONTROLS
-- ================================

-- Laptop multimedia keys for volume and LCD brightness
hl.bind("XF86AudioRaiseVolume",  hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"), { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume",  hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),      { locked = true, repeating = true })
hl.bind("XF86AudioMute",         hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),     { locked = true, repeating = true })
hl.bind("XF86AudioMicMute",      hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"),   { locked = true, repeating = true })
hl.bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd("brightnessctl -e4 -n2 set 5%+"),                  { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightnessctl -e4 -n2 set 5%-"),                  { locked = true, repeating = true })

-- Requires playerctl
hl.bind("XF86AudioNext",  hl.dsp.exec_cmd("playerctl next"),       { locked = true })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioPlay",  hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioPrev",  hl.dsp.exec_cmd("playerctl previous"),   { locked = true })

-- ================================
-- KEYBINDINGS - WINDOW TILING
-- ================================

hl.bind("SUPER + F", hl.dsp.window.fullscreen({ mode = "fullscreen" }))

-- Close window
hl.bind("SUPER + Q", function()
  -- in the Alt-Tab switcher it is the highlighted window that goes
  if not switcher_quit() then hl.dispatch(hl.dsp.window.close()) end
end)
hl.bind("SUPER + W", hl.dsp.send_shortcut({ mods = "CTRL", key = "W" }))

-- Scratch (special) workspace: toggle it, or send the active window there
hl.bind("SUPER + S",         hl.dsp.workspace.toggle_special(SCRATCH))
hl.bind("SUPER + SHIFT + S", hl.dsp.window.move({ workspace = "special:" .. SCRATCH }))

-- Control tiling
hl.bind("SUPER + J",         hl.dsp.layout("togglesplit")) -- dwindle: flip the split between side-by-side and stacked
hl.bind("SUPER + SHIFT + J", hl.dsp.layout("swapsplit"))   -- dwindle: swap the two sides of the current split
hl.bind("SUPER + P",         hl.dsp.window.pseudo())       -- dwindle

-- Rotate the active window through the layout: swap it with the next/previous window
-- (SUPER+SHIFT+arrows still swap with a neighbour in a direction)
-- Swap mode: the windows get numbers; press two and they change places
hl.bind("SUPER + A",         hl.dsp.exec_cmd(QS .. "swap toggle"))
hl.bind("SUPER + R",         hl.dsp.window.swap({ next = true }))
hl.bind("SUPER + SHIFT + R", hl.dsp.window.swap({ prev = true }))

-- Move focus with mainMod + arrow keys
hl.bind("SUPER + left",  hl.dsp.focus({ direction = "left" }))
hl.bind("SUPER + right", hl.dsp.focus({ direction = "right" }))
hl.bind("SUPER + up",    hl.dsp.focus({ direction = "up" }))
hl.bind("SUPER + down",  hl.dsp.focus({ direction = "down" }))

-- Switch workspaces with ALT + [0-9] (keycodes 10-19)
-- Move active window to a workspace with ALT + SHIFT + [0-9]
-- (An experiment.) The number counts along the workspaces in the bar: with 1,
-- 2, 3 and 9 there, ALT + 4 is workspace 9. A number past the end of the bar
-- is the workspace of that number, as before: ALT + 5 there opens workspace 5
-- (after which 5 is the fourth in the bar, and 9 the fifth).
-- Workspaces 1-3 are always in the bar ("persistent-workspaces" in
-- quickshell/bar.jsonc), open or not, so they are always counted.
local always = { 1, 2, 3 }
local function listed(n)
  local monitor = hl.get_active_monitor()
  local ids, seen = {}, {}
  for _, id in ipairs(always) do
    ids[#ids + 1], seen[id] = id, true
  end
  for _, ws in ipairs(hl.get_workspaces()) do
    if ws.id and ws.id > 0 and not ws.special and not seen[ws.id]
        and (not ws.monitor or not monitor or ws.monitor.name == monitor.name) then
      ids[#ids + 1] = ws.id
    end
  end
  table.sort(ids)
  return ids[n] or n
end
for i = 1, 10 do
  hl.bind("ALT + code:" .. (i + 9),         function() hl.dispatch(hl.dsp.focus({ workspace = listed(i) })) end)
  hl.bind("ALT + SHIFT + code:" .. (i + 9), function() hl.dispatch(hl.dsp.window.move({ workspace = listed(i) })) end)
end

-- Swap active window with the one next to it with mainMod + SHIFT + arrow keys
hl.bind("SUPER + SHIFT + left",  hl.dsp.window.swap({ direction = "left" }))
hl.bind("SUPER + SHIFT + right", hl.dsp.window.swap({ direction = "right" }))
hl.bind("SUPER + SHIFT + up",    hl.dsp.window.swap({ direction = "up" }))
hl.bind("SUPER + SHIFT + down",  hl.dsp.window.swap({ direction = "down" }))
hl.bind("SUPER + SHIFT + X",     hl.dsp.window.move({ monitor = "+1" }))

-- Resize active window
hl.bind("ALT + minus",         hl.dsp.window.resize({ x = -100, y = 0, relative = true }))
hl.bind("ALT + equal",         hl.dsp.window.resize({ x = 100, y = 0, relative = true }))
hl.bind("ALT + SHIFT + minus", hl.dsp.window.resize({ x = 0, y = -100, relative = true }))
hl.bind("ALT + SHIFT + equal", hl.dsp.window.resize({ x = 0, y = 100, relative = true }))

-- Scroll through existing workspaces with mainMod + scroll
hl.bind("SUPER + mouse_down", hl.dsp.focus({ workspace = "e+1" }))
hl.bind("SUPER + mouse_up",   hl.dsp.focus({ workspace = "e-1" }))

-- Step to the workspace on either side, as a three-finger swipe does
-- (the keyboard sends these from left thumb + right thumb + H/L)
-- Workspace animations are off everywhere else, so the slide is switched on
-- for this one change and off again once it has run (speed 3 is 300 ms).
local slides = 0
local function slide_to(workspace)
  return function()
    slides = slides + 1
    local mine = slides
    hl.animation({ leaf = "workspaces", enabled = true, speed = 3, bezier = "easeOutQuint", style = "slide" })
    hl.dispatch(hl.dsp.focus({ workspace = workspace }))
    hl.timer(function()
      -- a later press is still sliding: leave it to that one's timer
      if mine == slides then hl.animation({ leaf = "workspaces", enabled = false }) end
    end, { timeout = 400, type = "oneshot" })
  end
end
hl.bind("SUPER + CTRL + left",  slide_to("e-1"))
hl.bind("SUPER + CTRL + right", slide_to("e+1"))

-- Move/resize windows with mainMod + LMB/RMB and dragging
hl.bind("SUPER + mouse:272", hl.dsp.window.drag(),   { mouse = true })
hl.bind("SUPER + mouse:273", hl.dsp.window.resize(), { mouse = true })
-- On the laptop the same without a button, which a trackpad makes awkward:
-- hold Alt+` and the window follows the pointer, hold Alt+Shift+` and its
-- size does; let go to leave it there.
if HOST == "defiant" then
  hl.bind("ALT + grave",         hl.dsp.window.drag(),   { mouse = true })
  hl.bind("ALT + SHIFT + grave", hl.dsp.window.resize(), { mouse = true })
end

-- ================================
-- KEYBINDINGS - UTILITIES
-- ================================

-- Trackpad toggle. The script turns the trackpad off with hl.device and notes
-- it in /tmp/trackpad_state; read here, so that a reload of this file does
-- not turn the trackpad back on behind its back.
pcall(function()
  local state = io.open("/tmp/trackpad_state")
  if not state then return end
  local off = state:read("l") == "false"
  state:close()
  if off then
    hl.device({ name = "uniw0001:00-093a:0255-touchpad", enabled = false })
    hl.config({ cursor = { invisible = true, no_warps = true } }) -- and no pointer either
  end
end)
hl.bind("XF86TouchpadToggle", hl.dsp.exec_cmd("~/.config/hypr/scripts/trackpad-toggle.sh"), { locked = true })
hl.bind("SUPER + period", hl.dsp.exec_cmd("~/.config/hypr/scripts/trackpad-toggle.sh"))

-- Launching
hl.bind("SUPER + space", hl.dsp.exec_cmd(QS .. "launcher toggle"))

-- Clipboard history
hl.bind("SUPER + v", hl.dsp.exec_cmd(QS .. "clipboard toggle"))

-- Notifications
hl.bind("SUPER + comma", hl.dsp.exec_cmd(QS .. "notifications toggle"))

-- The layout panel under the window title, opened to stay (again to close)
hl.bind("SUPER + bracketright", hl.dsp.exec_cmd(QS .. "layout panel"))

-- Screenshots
-- Quickshell's screenshot tool: Print opens the editor, with Shift it copies and saves straight away, with Super the editor copies HTML.
hl.bind("Print", hl.dsp.exec_cmd(QS .. "screenshot edit"))
hl.bind("SHIFT + Print", hl.dsp.exec_cmd(QS .. "screenshot take"))
hl.bind("SUPER + Print", hl.dsp.exec_cmd(QS .. "screenshot html"))

-- Smiley menu
hl.bind("CTRL + ALT + SUPER + S", hl.dsp.exec_cmd(QS .. "emoji toggle"))

-- Power menu
local power_menu = QS .. "power toggle"
hl.bind("XF86PowerOff", hl.dsp.exec_cmd(power_menu), { locked = true })
hl.bind("SUPER + Escape", peek_end("cancel", power_menu)) -- Escape during Super-Tab only ends that

-- Lock (through logind, so hypridle locks the same way as on lid close / idle: scripts/lock.sh)
hl.bind("SUPER + L", hl.dsp.exec_cmd("loginctl lock-session"))

-- ================================
-- THEME OVERRIDES (farv)
-- ================================

-- The farv theme system ships hyprlang-format theme files, so instead of
-- source-ing them, parse the active border gradient out of the current theme.
-- Falls back to the colors set above if the file is missing or unparseable.
local ok, err = pcall(function()
  local path = os.getenv("HOME") .. "/.config/farv/current/hyprland.conf"
  for line in io.lines(path) do
    local value = line:match("col%.active_border%s*=%s*(.+)")
    if value then
      local colors = {}
      for color in value:gmatch("rgba?%(%x+%)") do
        table.insert(colors, color)
      end
      local angle = tonumber(value:match("(%-?%d+)deg"))
      if #colors > 0 then
        hl.config({
          general = {
            col = {
              active_border = { colors = colors, angle = angle or 0 },
            },
          },
        })
      end
      break
    end
  end
end)
if not ok then
  print("farv theme override not applied: " .. tostring(err))
end

-- ================================
-- ARRANGEMENTS
-- ================================

-- "Floating" is the one arrangement that is no layout of Hyprland's: every
-- window of the workspace floats, to be put anywhere at any size. The windows
-- floated for it carry a tag, so that only they are tiled again when another
-- arrangement is chosen, not a dialog or a window that floats by a rule.
local AFLOAT = "afloat"
local afloat = {} -- workspace id (as text) -> true

local function is_afloat(ws)
  return ws ~= nil and ws.id ~= nil and afloat[tostring(ws.id)] == true
end

local function tagged(win)
  if type(win.tags) == "table" then
    for _, tag in ipairs(win.tags) do
      if tag == AFLOAT then return true end
    end
  end
  return false
end

-- the part of a workspace's screen that windows may use, less a margin
local function free_area(ws)
  local m = ws.monitor
  if not m then return nil end
  local r, edge = m.reserved or {}, 16
  local x, y = m.x + (r.left or 0) + edge, m.y + (r.top or 0) + edge
  return {
    x = x, y = y,
    w = m.width / m.scale - (r.left or 0) - (r.right or 0) - 2 * edge,
    h = m.height / m.scale - (r.top or 0) - (r.bottom or 0) - 2 * edge,
  }
end

local function place(win, x, y, w, h)
  local it = "address:" .. win.address
  hl.dispatch(hl.dsp.window.resize({ x = math.floor(w), y = math.floor(h), window = it }))
  hl.dispatch(hl.dsp.window.move({ x = math.floor(x), y = math.floor(y), window = it }))
end

-- Float a tiled window: where it stood ("box", read before any window was
-- floated, as the rest fill the room of each one that goes), or a new one at a
-- moderate size, a step down and right of the one before it.
local function set_afloat(win, ws, box)
  local it = "address:" .. win.address
  hl.dispatch(hl.dsp.window.float({ action = "enable", window = it }))
  hl.dispatch(hl.dsp.window.tag({ tag = "+" .. AFLOAT, window = it }))
  local area = not box and free_area(ws)
  if area then
    local n = 0
    for _, other in ipairs(ws:get_windows()) do
      if other.floating and other.address ~= win.address then n = n + 1 end
    end
    local step = 40 * (n % 6)
    local w, h = area.w * 0.6, area.h * 0.7
    box = { x = area.x + (area.w - w) / 2 - 100 + step, y = area.y + (area.h - h) / 2 - 100 + step, w = w, h = h }
  end
  if box then place(win, box.x, box.y, box.w, box.h) end
end

local function set_tiled(win)
  local it = "address:" .. win.address
  hl.dispatch(hl.dsp.window.float({ action = "disable", window = it }))
  hl.dispatch(hl.dsp.window.tag({ tag = "-" .. AFLOAT, window = it }))
end

-- (global: the bar calls it when "Floating" is chosen for a workspace, or left)
function float_workspace(id, on)
  afloat[tostring(id)] = on or nil
  local ws = hl.get_workspace(tostring(id))
  if not ws then return end
  local boxes = {}
  for _, win in ipairs(ws:get_windows()) do
    if on and not win.floating and (win.fullscreen or 0) == 0 then
      boxes[#boxes + 1] = { win = win, x = win.at.x, y = win.at.y, w = win.size.x, h = win.size.y }
    elseif not on and win.floating and tagged(win) then
      set_tiled(win)
    end
  end
  for _, box in ipairs(boxes) do
    set_afloat(box.win, ws, box)
  end
end

-- (global: the layout panel's "Cascade" and "Grid") Put the floating windows
-- of the workspace in view in order: overlapping in steps, the focused one in
-- front, or side by side with none covered.
function float_arrange(how)
  local ws = hl.get_active_workspace()
  local area = is_afloat(ws) and free_area(ws)
  if not area then return end
  local wins = {}
  for _, win in ipairs(ws:get_windows()) do
    if win.floating and tagged(win) then wins[#wins + 1] = win end
  end
  if #wins == 0 then return end
  -- the window used last comes last, which is in front
  table.sort(wins, function(a, b) return a.focus_history_id > b.focus_history_id end)
  if how == "grid" then
    local cols = math.ceil(math.sqrt(#wins))
    local rows, gap = math.ceil(#wins / cols), 12
    local w, h = (area.w - gap * (cols - 1)) / cols, (area.h - gap * (rows - 1)) / rows
    for i, win in ipairs(wins) do
      local at = #wins - i -- the one in front goes top left
      place(win, area.x + (at % cols) * (w + gap), area.y + math.floor(at / cols) * (h + gap), w, h)
    end
  else
    local step = math.min(44, math.floor(area.h * 0.3 / math.max(1, #wins - 1)))
    local w, h = area.w * 0.62, area.h * 0.7
    local span = step * (#wins - 1)
    for i, win in ipairs(wins) do
      place(win, area.x + (area.w - w - span) / 2 + step * (i - 1), area.y + (area.h - h - span) / 2 + step * (i - 1), w, h)
      hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = "address:" .. win.address }))
    end
  end
end

-- a window that opens on such a workspace, or is sent to one, floats too;
-- one that is sent away from it is tiled again
hl.on("window.open", function(win)
  if win and not win.floating and is_afloat(win.workspace) then
    set_afloat(win, win.workspace)
  end
end)
hl.on("window.move_to_workspace", function(win, ws)
  if not win then return end
  ws = ws or win.workspace
  if is_afloat(ws) then
    if not win.floating then set_afloat(win, ws) end
  elseif win.floating and tagged(win) then
    set_tiled(win)
  end
end)

-- The arrangement chosen for each workspace in the bar (hover the window
-- title), one "id layout [orientation]" per line, so that the choices survive
-- a reload. "float" is ours (above); the others are Hyprland's layouts.
pcall(function()
  for line in io.lines((os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")) .. "/hypr-layouts") do
    local id, layout, orientation = line:match("^(%d+)%s+(%a+)%s*(%a*)")
    if id and layout == "float" then
      afloat[id] = true
    elseif id then
      local rule = { workspace = id, layout = layout }
      if orientation ~= "" then
        rule.layout_opts = { orientation = orientation }
      end
      hl.workspace_rule(rule)
    end
  end
end)

-- ================================
-- STYLE (farv)
-- ================================

-- Beside the colour theme farv keeps a style: the shape of things (see
-- "farv style"). Its tokens, key = value lines in style.conf, are laid over
-- the look set above. Without a style, or without a token, nothing changes.
local style = {}
pcall(function()
  for line in io.lines(os.getenv("HOME") .. "/.config/farv/current-style/style.conf") do
    local key, value = line:gsub("#.*$", ""):match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
    if key then
      style[key] = value
    end
  end
end)

local look = { general = {}, decoration = {} }
look.general.gaps_in = tonumber(style.gaps_in)
look.general.gaps_out = tonumber(style.gaps_out)
look.general.border_size = tonumber(style.border)
-- windows may have a size of their own, apart from the panels
look.decoration.rounding = tonumber(style.window_rounding) or tonumber(style.rounding)
if style.corner == "cut" then
  -- a straight line instead of a curve: the corners are sliced off
  look.decoration.rounding_power = 1.0
end
if style.shadow == "1" then
  -- wide and faint, so that windows seem to float a little above the wallpaper
  look.decoration.shadow = { enabled = true, range = 24, render_power = 3, color = "rgba(00000055)" }
end
hl.config(look)

-- Panels that are not fully solid show what is behind them, out of focus:
-- the bar and what hangs under it, the notifications, the level indicator
-- and the window switcher. Their shadows are fainter than ignore_alpha and
-- stay clear.
local solid = tonumber(style.opacity) or 1
if solid < 1 then
  hl.layer_rule({
    name = "quickshell-glass",
    match = { namespace = "^quickshell(:(toasts|osd|switcher))?$" },
    blur = true,
    blur_popups = true,
    ignore_alpha = math.min(0.6, solid * 0.75),
  })
end
