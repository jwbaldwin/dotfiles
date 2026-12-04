# Rex macOS preferences

Rex stores app settings in macOS preferences (`com.superlogical.rex`, `~/Library/Preferences/com.superlogical.rex.plist`), not in `~/.config/rex`. This file records James's portable Rex preferences so an agent can apply them on another Mac.

For the custom color palette (`Zinc Aurora`), see `~/.config/rex/themes/zinc-aurora.md`.

Machine-specific keys (`rex.client.label`, `rex.server.tailnet-hostname`, `RexSync.servers`, window frames, unread marks, and recent paths) are left out on purpose.

## Settings

### Appearance & window translucency

| Preference key | Type | Value |
| --- | --- | --- |
| `Workspace.appearance` | string | `dark` |
| `Workspace.darkThemeID` | string | `custom-3CDFFB57-3E04-481B-B1B1-D901B902E36A` |
| `Workspace.lightThemeID` | string | `merino-light` |
| `Workspace.interfaceStyle` | string | `modern` |
| `Workspace.experiments.isAdvancedAppearanceEnabled` | bool | `true` |
| `Workspace.usesAdvancedCustomization` | bool | `true` |
| `Workspace.windowTransparencyPercent` | int | `45` |
| `Workspace.windowBlurPercent` | int | `70` |
| `Workspace.windowSaturationPercent` | int | `75` |
| `Workspace.windowBrightnessPercent` | int | `0` |
| `Workspace.usesPaneGlass` | bool | `false` |
| `Workspace.tintsPanesWithProgramBackground` | bool | `true` |
| `Workspace.animationStyle` | string | `natural` |
| `Workspace.cursorShadersEnabled` | bool | `true` |
| `Workspace.cursorShader` | string | `comet` |

### Inactive panes & borders

| Preference key | Type | Value |
| --- | --- | --- |
| `Workspace.inactivePaneFadeMode` | string | `both` |
| `Workspace.inactivePaneContentOpacity` | float | `0.7045062822164949` |
| `Workspace.inactivePaneSurfaceOpacity` | float | `0.6999780794983526` |
| `Workspace.showsActivePaneBorder` | bool | `false` |
| `Workspace.usesInactiveWindowStyles` | bool | `false` |
| `Workspace.usesStandardInactiveWindowPaneStyles` | bool | `true` |

### Layout, tabs, & sidebar

| Preference key | Type | Value |
| --- | --- | --- |
| `Workspace.tabStyle` | string | `vertical` |
| `Workspace.tabsFillAvailableSpace` | bool | `false` |
| `Workspace.tabIconTintMode` | string | `off` |
| `Workspace.sidebarPosition` | string | `left` |
| `Workspace.sidebarCollapsed` | bool | `false` |
| `Workspace.sidebarShowsActivity` | bool | `false` |
| `Workspace.sidebarWidth` | float | `252` |
| `Workspace.activityGrouping` | string | `priority` |
| `Workspace.notificationPosition` | string | `bottom-right` |

### Terminal & input

| Preference key | Type | Value |
| --- | --- | --- |
| `Workspace.terminalFontName` | string | `Berkeley Mono Variable` |
| `Workspace.terminalFontPointSize` | float | `16` |
| `Workspace.terminalFontWeight` | float | `120` |
| `Workspace.terminalCellHeightPercent` | float | `10` |
| `Workspace.terminalFontSmoothing` | bool | `false` |
| `Workspace.terminalSmoothScrolling` | bool | `false` |
| `Workspace.terminalCopyOnSelect` | bool | `true` |
| `Workspace.terminalCustomSchemeLinks` | string | `ask` |
| `Workspace.listSearchVimMotions` | bool | `true` |

### Agents & developer options

| Preference key | Type | Value |
| --- | --- | --- |
| `rex.agents.names-sessions` | bool | `true` |
| `rex.client.remoteControl` | bool | `true` |
| `rex.developer-mode-enabled` | bool | `true` |

## Apply on another Mac

Quit Rex first — it holds preferences in memory and overwrites outside edits on quit. Install the `Zinc Aurora` custom theme record from `~/.config/rex/themes/zinc-aurora.md` as well if it isn't on that Mac yet.

```sh
osascript -e 'quit app "Rex Beta"'

# Appearance & window translucency
defaults write com.superlogical.rex Workspace.appearance -string dark
defaults write com.superlogical.rex Workspace.darkThemeID -string custom-3CDFFB57-3E04-481B-B1B1-D901B902E36A
defaults write com.superlogical.rex Workspace.lightThemeID -string merino-light
defaults write com.superlogical.rex Workspace.interfaceStyle -string modern
defaults write com.superlogical.rex Workspace.experiments.isAdvancedAppearanceEnabled -bool true
defaults write com.superlogical.rex Workspace.usesAdvancedCustomization -bool true
defaults write com.superlogical.rex Workspace.windowTransparencyPercent -int 45
defaults write com.superlogical.rex Workspace.windowBlurPercent -int 70
defaults write com.superlogical.rex Workspace.windowSaturationPercent -int 75
defaults write com.superlogical.rex Workspace.windowBrightnessPercent -int 0
defaults write com.superlogical.rex Workspace.usesPaneGlass -bool false
defaults write com.superlogical.rex Workspace.tintsPanesWithProgramBackground -bool true
defaults write com.superlogical.rex Workspace.animationStyle -string natural
defaults write com.superlogical.rex Workspace.cursorShadersEnabled -bool true
defaults write com.superlogical.rex Workspace.cursorShader -string comet

# Inactive panes & borders
defaults write com.superlogical.rex Workspace.inactivePaneFadeMode -string both
defaults write com.superlogical.rex Workspace.inactivePaneContentOpacity -float 0.7045062822164949
defaults write com.superlogical.rex Workspace.inactivePaneSurfaceOpacity -float 0.6999780794983526
defaults write com.superlogical.rex Workspace.showsActivePaneBorder -bool false
defaults write com.superlogical.rex Workspace.usesInactiveWindowStyles -bool false
defaults write com.superlogical.rex Workspace.usesStandardInactiveWindowPaneStyles -bool true

# Layout, tabs, & sidebar
defaults write com.superlogical.rex Workspace.tabStyle -string vertical
defaults write com.superlogical.rex Workspace.tabsFillAvailableSpace -bool false
defaults write com.superlogical.rex Workspace.tabIconTintMode -string off
defaults write com.superlogical.rex Workspace.sidebarPosition -string left
defaults write com.superlogical.rex Workspace.sidebarCollapsed -bool false
defaults write com.superlogical.rex Workspace.sidebarShowsActivity -bool false
defaults write com.superlogical.rex Workspace.sidebarWidth -float 252
defaults write com.superlogical.rex Workspace.activityGrouping -string priority
defaults write com.superlogical.rex Workspace.notificationPosition -string bottom-right

# Terminal & input
defaults write com.superlogical.rex Workspace.terminalFontName -string "Berkeley Mono Variable"
defaults write com.superlogical.rex Workspace.terminalFontPointSize -float 16
defaults write com.superlogical.rex Workspace.terminalFontWeight -float 120
defaults write com.superlogical.rex Workspace.terminalCellHeightPercent -float 10
defaults write com.superlogical.rex Workspace.terminalFontSmoothing -bool false
defaults write com.superlogical.rex Workspace.terminalSmoothScrolling -bool false
defaults write com.superlogical.rex Workspace.terminalCopyOnSelect -bool true
defaults write com.superlogical.rex Workspace.terminalCustomSchemeLinks -string ask
defaults write com.superlogical.rex Workspace.listSearchVimMotions -bool true

# Agents & developer options
defaults write com.superlogical.rex rex.agents.names-sessions -bool true
defaults write com.superlogical.rex rex.client.remoteControl -bool true
defaults write com.superlogical.rex rex.developer-mode-enabled -bool true

open -a "Rex Beta"
```
