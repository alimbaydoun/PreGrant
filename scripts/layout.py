"""Write Finder's icon positions directly, without controlling Finder or requesting Automation."""
import pathlib
import sys
from ds_store import DSStore
from mac_alias import Alias

root = pathlib.Path(sys.argv[1])
background = Alias.for_file(str(root / ".background" / "install.png"))
background.volume.posix_path = b"/Volumes/PreGrant"
with DSStore.open(str(root / ".DS_Store"), "w+") as store:
    store["."]["vSrn"] = ("long", 1)
    store["."]["icvl"] = ("type", b"icnv")
    store["."]["bwsp"] = dict(ShowStatusBar=False, ShowToolbar=False, ShowTabView=False,
                              ShowPathbar=False, ShowSidebar=False, ContainerShowSidebar=False, SidebarWidth=0,
                              PreviewPaneVisibility=False, WindowBounds="{{180, 160}, {640, 320}}")
    store["."]["icvp"] = dict(viewOptionsVersion=1, backgroundType=2,
                              backgroundColorRed=1., backgroundColorGreen=1., backgroundColorBlue=1.,
                              backgroundImageAlias=background.to_bytes(), arrangeBy="none",
                              gridOffsetX=0., gridOffsetY=0., gridSpacing=100., iconSize=100.,
                              textSize=13., labelOnBottom=True, showIconPreview=True,
                              showItemInfo=False, scrollPositionX=0., scrollPositionY=0.)
    store["PreGrant.app"]["Iloc"] = (165, 158)
    store["Applications"]["Iloc"] = (475, 158)
