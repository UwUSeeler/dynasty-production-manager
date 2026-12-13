-- Dynasty Production Manager for Medieval Dynasty / UE4SS 4.x.
-- All mutable runtime data is scoped to this mod instance, never _G.
local source=debug and debug.getinfo and debug.getinfo(1,'S').source or ''
local root=source:match('^@(.*)[/\\][Ss]cripts[/\\][Mm]ain%.lua$')
require('ps_runtime').new(root).launch()
