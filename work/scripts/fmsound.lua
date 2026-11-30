-- The sound drivers' output: the US driver (bank 12) and, with fm_sound, the Japanese
-- release's (bank 36), which bank 12's selectors pick when the FM unit is there. Mesen's Lua
-- sees no port writes, so the scenario puts an exec callback on every output instruction of
-- each driver's bank - out ($7F) / ($F0) / ($F1), otir, outi, out (c),h / (c),l - and records
-- what each writes, while that bank is paged.
--   * fm=1 or fm=0: the FM flag ($C000) the power-on check must leave (run with --no-fm for 0);
--   * then, from the field, every request the driver takes, one at a time through $C004:
--     music $81-$94 (180 frames each), effects $A0-$CF and $D0-$D9 (60 frames each). For each
--     one the log has
--       psg   the PSG's registers (three tone periods, the noise, four volumes) at every frame's
--             end, decoded from the writes, as runs of equal states: their count and a hash of
--             (state, frames), from the first change after the request (what is heard, whatever
--             redundant writes made it, and a frame's delay in starting does not count);
--       w     the PSG writes and the FM writes: counts;
--       fm    the FM writes' hash (frame since the request, register, value).
--     With fm=1 every music request must write to the FM unit; with fm=0 nothing may (the US
--     driver plays: its PSG states must match a build without fm_sound, tools/fmcompare.py).
-- Compare two runs with tools/fmcompare.py. Bounded: the new game to the field, then a fixed
-- list of requests with fixed waits.

local EXPECT = PS1.params.fm and tonumber(PS1.params.fm)
local function rom(a) return emu.read(a, emu.memType.smsPrgRom) end
local BANKS = { 12 }
local SEL = 12 * 0x4000 + 0x3FD0          -- fm_sound's selector: ld a, ($C000) / ... / ld a, bank
if rom(SEL) == 0x3A and rom(SEL + 1) == 0x00 and rom(SEL + 2) == 0xC0 then
  BANKS[2] = rom(SEL + 8)
end

-- the PSG's registers: tone 1-3 (10 bits), noise (4), volume 1-4 (4); latched register
local psg = { 0, 0, 0, 0, 15, 15, 15, 15 }
local latch = 1
local function psg_write(v)
  if v & 0x80 ~= 0 then
    local ch, vol = (v >> 5) & 3, (v >> 4) & 1
    latch = vol == 1 and 5 + ch or 1 + ch
    if vol == 1 or ch == 3 then psg[latch] = v & 15
    else psg[latch] = (psg[latch] & 0x3F0) | (v & 15) end
  elseif latch <= 3 then
    psg[latch] = (psg[latch] & 15) | ((v & 0x3F) << 4)
  else
    psg[latch] = v & 15
  end
end

local cur = nil                          -- the request being recorded
local function mix(h, x) return ((h ~ x) * 16777619) & 0xFFFFFFFF end
local function emit(port, v)
  if port == 0x7F then psg_write(v) end
  if not cur then return end
  if port == 0x7F then cur.pw = cur.pw + 1
  else
    cur.fw = cur.fw + 1
    cur.fh = mix(mix(mix(cur.fh, PS1_frame - cur.start), port), v)
  end
end

local function st() return emu.getState() end
local ops = 0
for _, bank in ipairs(BANKS) do
local BASE = bank * 0x4000
for off = 0, 0x17FF do
  local a, b = rom(BASE + off), rom(BASE + off + 1)
  local cpu = 0x8000 + off
  local f
  if a == 0xD3 and (b == 0x7F or b == 0xF0 or b == 0xF1) then
    f = function() emit(b, st()["cpu.a"]) end
  elseif a == 0xED and b == 0xB3 then        -- otir: b bytes from hl to port c
    f = function()
      local s = st()
      local n = s["cpu.b"] == 0 and 256 or s["cpu.b"]
      local hl = s["cpu.h"] * 256 + s["cpu.l"]
      for k = 0, n - 1 do emit(s["cpu.c"], emu.read(hl + k, emu.memType.smsMemory)) end
    end
  elseif a == 0xED and b == 0xA3 then        -- outi
    f = function()
      local s = st()
      emit(s["cpu.c"], emu.read(s["cpu.h"] * 256 + s["cpu.l"], emu.memType.smsMemory))
    end
  elseif a == 0xED and (b == 0x61 or b == 0x69) then   -- out (c), h / l
    f = function()
      local s = st()
      emit(s["cpu.c"], b == 0x61 and s["cpu.h"] or s["cpu.l"])
    end
  end
  if f then
    ops = ops + 1
    emu.addMemoryCallback(function() if ram(0xDFFF) == bank then f() end end, emu.callbackType.exec, cpu)
  end
end
end

local function state()
  -- a silent channel's period is not heard: volume 15 is off
  local s = {}
  for k = 1, 3 do s[k] = psg[4 + k] == 15 and -1 or psg[k] end
  s[4] = psg[8] == 15 and -1 or psg[4]
  for k = 5, 8 do s[k] = psg[k] end
  return table.concat(s, ",")
end

PS1_frame = 0
emu.addEventCallback(function()
  PS1_frame = PS1_frame + 1
  if not cur then return end
  local s = state()
  if s == cur.last then cur.len = cur.len + 1 return end
  if cur.changed then cur.runs[#cur.runs + 1] = cur.last .. "x" .. cur.len end
  cur.changed = true
  cur.last, cur.len = s, 1
end, emu.eventType.endFrame)

local function request(id, frames)
  cur = { start = PS1_frame, pw = 0, fw = 0, fh = 2166136261, runs = {}, last = state(), len = 0 }
  poke(0xC004, id)
  wait(frames)
  local r = cur
  cur = nil
  local h = 2166136261
  for _, run in ipairs(r.runs) do
    for i = 1, #run do h = mix(h, run:byte(i)) end
    h = mix(h, 0x7C)
  end
  log(string.format("request %02X: psg %d %08X w %d %d fm %08X", id, #r.runs, h, r.pw, r.fw, r.fh))
  if PS1.params.dump == "all" or PS1.params.dump == string.format("%02X", id) then   -- dump=81 or all
    for k, run in ipairs(r.runs) do log(string.format("  run %d: %s", k, run)) end
  end
  return r
end

function scenario()
  log(string.format("sound banks %s, %d output instructions", table.concat(BANKS, " "), ops))
  wait(60)
  log(string.format("FM flag $C000 = %d", ram(0xC000)))
  if EXPECT and ram(0xC000) ~= EXPECT then
    error(string.format("the FM flag is %d, not %d", ram(0xC000), EXPECT))
  end
  new_game_to_field(40)
  wait(120)
  local silent = {}
  for id = 0x81, 0x94 do
    local r = request(id, 180)
    if EXPECT == 1 and r.fw == 0 then silent[#silent + 1] = string.format("%02X", id) end
    if EXPECT == 0 and r.fw ~= 0 then error(string.format("music %02X wrote to the FM unit without one", id)) end
  end
  for id = 0xA0, 0xD9 do
    local r = request(id, 60)
    if EXPECT == 0 and r.fw ~= 0 then error(string.format("request %02X wrote to the FM unit without one", id)) end
  end
  if #silent > 0 then error("music with no FM writes: " .. table.concat(silent, " ")) end
  log(string.format("FM flag $C000 = %d at the end", ram(0xC000)))
  shot("field")
end
