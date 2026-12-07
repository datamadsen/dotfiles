#!/bin/bash
# Copies the PNG on stdin as an <img> tag with the picture inline (satty's
# copy command for the "html" screenshot mode in shot.sh).
B64=$(base64 -w 0)
echo -n "<img src=\"data:image/png;base64,${B64}\">" | wl-copy
