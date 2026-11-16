-- WezTerm, installed for a side-by-side trial against roxterm (still the
-- default on $mod+Return). Opened with $mod+Shift+Return in i3.
--
-- Tuned for this machine: one CPU core, Intel UHD 630 doing the rendering,
-- 3840x2160 panel at 192 DPI. Anything that redraws on a timer is off, so an
-- idle window costs nothing.
--
-- Per-window, unsaved theme/font switching, same keys as roxterm's rxstyle:
--   Ctrl+Alt+T / Ctrl+Alt+F               next theme / next font
--   Ctrl+Alt+Shift+T / Ctrl+Alt+Shift+F   picker (type to filter, Enter, Esc)
--   Ctrl+Alt+R                            back to this file's defaults
-- and from the shell, `wtheme` / `wfont` (~/bin/wstyle), which mirror roxterm's
-- `theme` / `font`, including `save`.
--
-- The choices live in themes.txt and fonts.txt next to this file, read by
-- both this config and wstyle. Switching uses window:set_config_overrides,
-- which lasts until the window closes. This file reloads itself on save.

local wezterm = require 'wezterm'
local act = wezterm.action
local config = wezterm.config_builder()

-- Same look as roxterm. wstyle's `save` rewrites these two lines.
config.font = wezterm.font('JetBrainsMono Nerd Font Mono', { weight = 450 })
config.color_scheme = 'Tokyo Night'
config.font_size = 22
config.dpi = 192            -- matches Xft.dpi in ~/.Xresources

-- Under i3 a window cannot resize itself. With this left on, a font change
-- makes WezTerm ask for a new size to keep the same rows x columns, i3
-- refuses, and the unclaimed strip on the right/bottom stays black.
config.adjust_window_size_when_changing_font_size = false

-- CPU: no timers. Blinking text/cursor and animations each force redraws.
config.cursor_blink_rate = 0
config.text_blink_rate = 0
config.text_blink_rate_rapid = 0
config.animation_fps = 1
config.max_fps = 60

-- i3 tiles and decorates; tmux exists. Keep the chrome minimal.
config.window_decorations = 'NONE'
config.hide_tab_bar_if_only_one_tab = true
config.window_padding = { left = 4, right = 4, top = 4, bottom = 4 }
config.audible_bell = 'Disabled'
config.check_for_updates = false

-- Shift+Enter reaches Claude Code without /terminal-setup.
config.enable_kitty_keyboard = true

local function read_list(name)
  local path = wezterm.config_dir .. '/' .. name
  wezterm.add_to_config_reload_watch_list(path)
  local list = {}
  local ok = pcall(function()
    for line in io.lines(path) do
      if line:match('%S') then table.insert(list, line) end
    end
  end)
  if not ok or #list == 0 then wezterm.log_error('wstyle: cannot read ' .. path) end
  return list
end
local lists = { theme = read_list('themes.txt'), font = read_list('fonts.txt') }

-- Per-window state. wezterm.GLOBAL survives config reloads; plain Lua
-- tables do not. Keys are strings because GLOBAL only takes those.
--   cur   the chosen theme/font name, nil = this file's default
--   saved the value before a picker opened, for Esc to restore
wezterm.GLOBAL.wstyle = wezterm.GLOBAL.wstyle or {}
local function st(window, kind)
  local key = tostring(window:window_id()) .. ':' .. kind
  return wezterm.GLOBAL.wstyle[key] or {}, function(v) wezterm.GLOBAL.wstyle[key] = v end
end

local function apply(window, kind, name)
  local o = window:get_config_overrides() or {}
  if kind == 'theme' then
    o.color_scheme = name
  else
    o.font = name and wezterm.font(name) or nil
  end
  window:set_config_overrides(o)
  local s, put = st(window, kind)
  put({ cur = name, saved = s.saved })
end

local function index_of(list, value)
  for i, v in ipairs(list) do if v == value then return i end end
  return 0
end

local function cycle(window, kind, step)
  local list = lists[kind]
  local s = st(window, kind)
  local i = index_of(list, s.cur)
  if i == 0 then
    i = kind == 'theme' and index_of(list, config.color_scheme) or 1
  end
  i = (i - 1 + step) % #list + 1
  apply(window, kind, list[i])
end

local function picker(kind)
  local choices = {}
  for _, v in ipairs(lists[kind]) do table.insert(choices, { label = v }) end
  return act.InputSelector {
    title = kind,
    choices = choices,
    fuzzy = true,
    action = wezterm.action_callback(function(window, _, _, label)
      if label then apply(window, kind, label) end
    end),
  }
end

-- Commands from ~/bin/wstyle arrive as the user variable "wstyle", set with
-- OSC 1337 SetUserVar. Value: "<kind>\t<verb>\t<arg>\t<nonce>". The nonce
-- makes every command a change, so repeating one still fires the event.
--   set NAME | next | prev | reset | begin (picker opened) | cancel (Esc)
wezterm.on('user-var-changed', function(window, _, name, value)
  if name ~= 'wstyle' then return end
  local kind, verb, arg = value:match('^(%a+)\t(%a+)\t([^\t]*)')
  if not lists[kind] then return end
  local s, put = st(window, kind)
  if verb == 'set' then apply(window, kind, arg)
  elseif verb == 'next' then cycle(window, kind, 1)
  elseif verb == 'prev' then cycle(window, kind, -1)
  elseif verb == 'reset' then apply(window, kind, nil)
  elseif verb == 'begin' then put({ cur = s.cur, saved = s.cur or false })
  elseif verb == 'cancel' then
    if s.saved ~= nil then apply(window, kind, s.saved or nil) end
  end
end)

config.keys = {
  { key = 't', mods = 'CTRL|ALT', action = wezterm.action_callback(function(w) cycle(w, 'theme', 1) end) },
  { key = 'f', mods = 'CTRL|ALT', action = wezterm.action_callback(function(w) cycle(w, 'font', 1) end) },
  { key = 'T', mods = 'CTRL|ALT|SHIFT', action = picker('theme') },
  { key = 'F', mods = 'CTRL|ALT|SHIFT', action = picker('font') },
  { key = 'r', mods = 'CTRL|ALT', action = wezterm.action_callback(function(w)
      apply(w, 'theme', nil); apply(w, 'font', nil)
    end) },
}

return config
