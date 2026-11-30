-- The dialogue window's edges and the face's tiles, page by page (vwf_dialogue; with or without
-- narrow_dialogue). A person's conversation without walking, as forcetalk.lua (talk=N, default 1,
-- Suelo); best run on a trial build whose lines reach the full 80 px (wide glyphs, narrow ones,
-- a {NAME} at its widest, three lines to a page for the scroll, a {CLR}). At every page:
--   * the frame: rows 18-23 from dialogue_col() - 1, its corners, edges and sides where they belong;
--   * each text line: its upper row (r19, r21) blank ($C0) and its lower row (r20, r22) either
--     blank or exactly one line's 10 tiles in order ($EC-$F5 or $F6-$FF): a line never writes a
--     cell past its 10, nor onto the right edge;
--   * the cells beside the window (rows 18-23, every other column) as they were when it opened;
--   * the tile patterns outside $EC-$FF as they were when it opened: the face draws into no other
--     tile;
--   * the ink's rightmost pixel of each line (logged: a full line's reaches 78-79 of 80).
-- After the window closes no frame or face tile is left on rows 18-23.
-- Bounded: the new game to the field, 5 presses to open, 30 pages.

local FRAME = { corner = 0x1F1, top = 0x1F2, side = 0x1F3 }

local function patterns()                -- every tile's pattern but the face's $EC-$FF
  local s = {}
  for a = 0, 0x37FF do
    if a < 0xEC * 32 or a >= 0x100 * 32 then s[#s + 1] = vram(a) end
  end
  return s
end

local function same(a, b)
  if #a ~= #b then return false end
  for i = 1, #a do if a[i] ~= b[i] then return false, i end end
  return true
end

local function beside(c0, c1)            -- rows 18-23 outside columns c0..c1
  local s = {}
  for r = 18, 23 do
    for c = 0, 31 do
      if c < c0 or c > c1 then s[#s + 1] = vram(0x3800 + r * 64 + c * 2) + 256 * vram(0x3800 + r * 64 + c * 2 + 1) end
    end
  end
  return s
end

local function cellt(r, c)
  local a = 0x3800 + r * 64 + c * 2
  return vram(a) + 256 * (vram(a + 1) & 1)
end

-- the rightmost inked pixel of the line on lower row r from column c (10 tiles), or -1
local function ink_right(r, c)
  local right = -1
  for k = 0, 9 do
    local t = cellt(r, c + k)
    if t >= 0xEC and t <= 0xFF then
      for y = 0, 7 do
        local b = vram(t * 32 + y * 4 + 1)
        for x = 0, 7 do
          if b & (0x80 >> x) ~= 0 and 8 * k + x > right then right = 8 * k + x end
        end
      end
    end
  end
  return right
end

local function check_page(page, c, w, pat0, side0)
  local l, rgt = c - 1, c - 1 + w - 1   -- the frame's columns
  local function want(r, col, t, what)
    if cellt(r, col) ~= t then
      error(string.format("page %d: r%d c%d is $%03X, not the %s $%03X", page, r, col, cellt(r, col), what, t))
    end
  end
  want(18, l, FRAME.corner, "corner") want(18, rgt, FRAME.corner, "corner")
  want(23, l, FRAME.corner, "corner") want(23, rgt, FRAME.corner, "corner")
  for col = l + 1, rgt - 1 do want(18, col, FRAME.top, "top edge") want(23, col, FRAME.top, "bottom edge") end
  for r = 19, 22 do want(r, l, FRAME.side, "left side") want(r, rgt, FRAME.side, "right side") end
  for _, r in ipairs({ 19, 21 }) do
    for col = c, rgt - 1 do want(r, col, 0xC0, "blank upper row") end
  end
  local inks = {}
  for _, r in ipairs({ 20, 22 }) do
    local first = cellt(r, c)
    if first == 0xC0 then
      for col = c, rgt - 1 do want(r, col, 0xC0, "blank line") end
      inks[#inks + 1] = "blank"
    else
      if first ~= 0xEC and first ~= 0xF6 then
        error(string.format("page %d: r%d starts with tile $%03X, not a line's first ($EC, $F6)", page, r, first))
      end
      for k = 0, 9 do want(r, c + k, first + k, "line tile") end
      for col = c + 10, rgt - 1 do want(r, col, 0xC0, "blank past the line") end
      inks[#inks + 1] = tostring(ink_right(r, c))
    end
  end
  local ok, at = same(side0, beside(l, rgt))
  if not ok then error(string.format("page %d: a cell beside the window changed (%d)", page, at)) end
  ok, at = same(pat0, patterns())
  if not ok then error(string.format("page %d: a tile outside $EC-$FF changed (pattern byte %d)", page, at)) end
  log(string.format("page %d: frame, lines and tiles ok; ink to px %s", page, table.concat(inks, ", ")))
end

function scenario()
  local id = tonumber(PS1.params.talk or 1)
  new_game_to_field(40)
  wait(60)
  for try = 1, 5 do
    poke(0xC2DB, id)
    press("one", 4, 0)
    if pcall(wait_until, window_open, 120, "the window") then break end
    if try == 5 then error("no window for talk id " .. id .. " in 5 tries") end
  end
  local pat0 = patterns()
  wait_until(at_button_wait, 600, "the first page")
  local c = dialogue_col()
  local w = c == 11 and 12 or 20
  local side0 = beside(c - 1, c - 1 + w - 1)
  log(string.format("talk id %d: the window at c%d, %d cells (text from c%d)", id, c - 1, w, c))
  local pages = 0
  for page = 1, 30 do
    wait_until(function() return at_button_wait() or not window_open() end, 600,
               "a button wait or the window to close")
    if not window_open() then break end
    wait(2)
    pages = page
    log(string.format("page %d (window): %s", page, table.concat(dialogue_text(), " / ")))
    shot(string.format("edge%02d", page))
    check_page(page, c, w, pat0, side0)
    press("one", 4, 6)
    if page == 30 then error("the window still open after 30 pages") end
  end
  wait(30)
  for r = 18, 23 do
    for col = 0, 31 do
      local t = cellt(r, col)
      if (t >= 0xEC and t <= 0xFF) or t == FRAME.corner or t == FRAME.top or t == FRAME.side then
        error(string.format("after closing: r%d c%d still shows $%03X", r, col, t))
      end
    end
  end
  log(string.format("window closed after %d pages; rows 18-23 clear of it", pages))
  shot("after")
end
