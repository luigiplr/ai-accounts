# dmgbuild settings for scripts/make-dmg.sh: the app on the left, Applications on the right,
# over assets/dmg-background.tiff (drawn by scripts/make-dmg-background.swift for this layout).
# make-dmg.sh passes the paths in with -D.
import os.path

app = defines["app"]  # noqa: F821 (dmgbuild provides `defines`)
name = os.path.basename(app)

files = [app]
symlinks = {"Applications": "/Applications"}
hide_extensions = [name]

icon = defines["volume_icon"]  # noqa: F821
background = defines["background"]  # noqa: F821

# Compressed with LZFSE, read-only. Opens on macOS 10.11 and later; the app itself needs 14.
format = "ULFO"
filesystem = "HFS+"

# A plain window: no toolbar, sidebar, path or status bar. The position is where it opens.
# The size is the whole window's: the background's 660 x 400 points under a 32-point title bar.
# (Finder still shows a path bar, over the bottom of the picture, to anyone who turned it on
# for every window.)
window_rect = ((200, 120), (660, 432))
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
default_view = "icon-view"
include_icon_view_settings = True
include_list_view_settings = False

icon_size = 128
text_size = 13
label_pos = "bottom"
arrange_by = None
show_icon_preview = False
icon_locations = {
    name: (165, 180),
    "Applications": (495, 180),
}
