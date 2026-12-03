# dmgbuild settings for Qullaq.dmg (https://dmgbuild.readthedocs.io).
#
#   dmgbuild -s scripts/dmg/settings.py \
#       -D app=build/dist/Qullaq.app \
#       -D background=build/dmg/background.png \
#       -D volume_icon=build/dmg/Qullaq.icns \
#       "Qullaq" build/dist/Qullaq.dmg
#
# The layout matches scripts/dmg/make-background.swift: a 640×400 window with the app on the
# left, the Applications link on the right and the pixel arrow between them.
import os.path

# `defines` is injected by dmgbuild.
application = defines["app"]  # noqa: F821
app_name = os.path.basename(application)

format = "ULFO"  # lzfse-compressed, read-only
filesystem = "HFS+"
files = [application]
symlinks = {"Applications": "/Applications"}
# No hide_extensions: it writes Finder info onto the bundle, which fails strict code-signature checks.

icon = defines.get("volume_icon") or None  # noqa: F821
background = defines.get("background") or None  # noqa: F821

window_rect = ((200, 140), (640, 400))
default_view = "icon-view"
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
show_icon_preview = False

icon_size = 112
text_size = 13
icon_locations = {
    app_name: (170, 180),
    "Applications": (470, 180),
}
