-- Snippet codes. SNP.<base64 of deflated body>.<crc32 of body>, see docs/Format.md.
-- Pure text in and out. Every decoded field is untrusted, even after the
-- checksum matches. Nothing here touches Daylight or the HUD.
local _, S = ...
S = S or {}
local bit = _G.bit
local byte, char, sub, find, format = string.byte, string.char, string.sub, string.find, string.format
local C = { VERSION = "1", PASTE_LIMIT = 45000, PACKED_LIMIT = 32768, BODY_LIMIT = 524288, ROW_LIMIT = 8192 }
S.Codes = C

local function fail(why) return nil, why end

-- Raw deflate through the client. Tests may swap in their own pair.
function C.Deflate(text)
    local E = _G.C_EncodingUtil
    if not (E and E.CompressString) then return end
    local ok, out = pcall(E.CompressString, text)
    if ok and type(out) == "string" then return out end
end
function C.Inflate(text)
    local E = _G.C_EncodingUtil
    if not (E and E.DecompressString) then return end
    local ok, out = pcall(E.DecompressString, text)
    if ok and type(out) == "string" then return out end
end

-- CRC-32/ISO-HDLC, reflected polynomial 0xedb88320.

local crcTable = {}
for i = 0, 255 do
    local c = i
    for _ = 1, 8 do
        if bit.band(c, 1) == 1 then c = bit.bxor(bit.rshift(c, 1), 0xedb88320) else c = bit.rshift(c, 1) end
    end
    crcTable[i] = c
end

function C.CRC(text)
    local c = 0xffffffff
    for i = 1, #text do
        c = bit.bxor(crcTable[bit.band(bit.bxor(c, byte(text, i)), 0xff)], bit.rshift(c, 8))
    end
    c = bit.bxor(c, 0xffffffff)
    if c < 0 then c = c + 4294967296 end
    return format("%08x", c)
end

-- RFC 4648 Base64 with canonical padding.

local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local enc, dec = {}, {}
for i = 1, 64 do
    enc[i - 1] = sub(alphabet, i, i)
    dec[byte(alphabet, i)] = i - 1
end

function C.ToBase64(text)
    local out, n = {}, #text
    for i = 1, n, 3 do
        local a, b, c = byte(text, i, i + 2)
        local v = a * 65536 + (b or 0) * 256 + (c or 0)
        out[#out + 1] = enc[bit.rshift(v, 18)] .. enc[bit.band(bit.rshift(v, 12), 63)]
            .. (b and enc[bit.band(bit.rshift(v, 6), 63)] or "=") .. (c and enc[bit.band(v, 63)] or "=")
    end
    return table.concat(out)
end

function C.FromBase64(text)
    local n = #text
    if n == 0 or n % 4 ~= 0 then return fail("Damaged code.") end
    local pad = sub(text, -2) == "==" and 2 or sub(text, -1) == "=" and 1 or 0
    local out = {}
    for i = 1, n, 4 do
        local a, b, c, d = byte(text, i, i + 3)
        local last = i + 3 == n
        a, b = dec[a], dec[b]
        if not a or not b then return fail("Damaged code.") end
        local cv = dec[c]
        local dv = dec[d]
        if last and pad == 2 then
            if c ~= 61 or d ~= 61 or bit.band(b, 15) ~= 0 then return fail("Damaged code.") end
            out[#out + 1] = char(a * 4 + bit.rshift(b, 4))
        elseif last and pad == 1 then
            if not cv or d ~= 61 or bit.band(cv, 3) ~= 0 then return fail("Damaged code.") end
            out[#out + 1] = char(a * 4 + bit.rshift(b, 4), bit.band(b, 15) * 16 + bit.rshift(cv, 2))
        else
            if not cv or not dv then return fail("Damaged code.") end
            out[#out + 1] = char(a * 4 + bit.rshift(b, 4), bit.band(b, 15) * 16 + bit.rshift(cv, 2),
                bit.band(cv, 3) * 64 + dv)
        end
    end
    return table.concat(out)
end

-- Text checks: valid UTF-8, no control bytes, and for display fields no
-- WoW markup pipes or bidirectional overrides.

local function utf8ok(s)
    local i, n = 1, #s
    while i <= n do
        local c = byte(s, i)
        if c < 0x20 or c == 0x7f then return false end
        if c < 0x80 then i = i + 1
        else
            local len, min
            if c >= 0xc2 and c <= 0xdf then len, min = 2, 0x80
            elseif c >= 0xe0 and c <= 0xef then len, min = 3, 0x800
            elseif c >= 0xf0 and c <= 0xf4 then len, min = 4, 0x10000
            else return false end
            if i + len - 1 > n then return false end
            local cp = bit.band(c, len == 2 and 0x1f or len == 3 and 0x0f or 0x07)
            for k = 1, len - 1 do
                local x = byte(s, i + k)
                if x < 0x80 or x > 0xbf then return false end
                cp = cp * 64 + (x - 0x80)
            end
            if cp < min or cp > 0x10ffff or (cp >= 0xd800 and cp <= 0xdfff) then return false end
            i = i + len
        end
    end
    return true
end

local function displayOK(s, limit)
    if #s > limit or not utf8ok(s) or find(s, "|", 1, true) then return false end
    -- U+202A..U+202E and U+2066..U+2069
    return not find(s, "\226\128[\170-\174]") and not find(s, "\226\129[\166-\169]")
end
C.DisplayOK = displayOK

-- Numbers: shortest C-locale form that reads back exactly.

local function isDecimal(t)
    return find(t, "^%-?%d+$") or find(t, "^%-?%d+%.%d+$") or find(t, "^%-?%d+e[%+%-]?%d+$")
        or find(t, "^%-?%d+%.%d+e[%+%-]?%d+$")
end

local function writeNumber(v)
    if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then return end
    if v == 0 then return "0" end
    for digits = 15, 17 do
        local t = format("%." .. digits .. "g", v)
        if tonumber(t) == v then return t end
    end
end

local function readNumber(t)
    if not isDecimal(t) then return end
    local v = tonumber(t)
    if not v or v ~= v or v == math.huge or v == -math.huge then return end
    return v
end
C.WriteNumber, C.ReadNumber = writeNumber, readNumber

local function channels(list, count, alpha)
    local out = {}
    for i = 1, count do
        local t = writeNumber(list[i])
        if not t or list[i] < 0 or list[i] > 1 then return end
        out[i] = t
    end
    if alpha and list[4] ~= nil then
        local t = writeNumber(list[4])
        if not t or list[4] < 0 or list[4] > 1 then return end
        out[4] = t
    end
    return table.concat(out, ",")
end

local function readChannels(text, allowAlpha)
    local out = {}
    for part in (text .. ","):gmatch("([^,]*),") do
        local v = readNumber(part)
        if not v or v < 0 or v > 1 then return end
        out[#out + 1] = v
    end
    if #out == 3 or (allowAlpha and #out == 4) then return out end
end

-- Lua value <-> wire text for each row type. Stored values travel as they
-- sit in the profile.

function C.Wire(kind, value)
    if kind == "toggle" then
        if type(value) == "boolean" then return value and "1" or "0" end
    elseif kind == "slider" then return writeNumber(value)
    elseif kind == "dropdown" then
        if type(value) == "string" then return "s" .. value end
        if type(value) == "boolean" then return value and "b1" or "b0" end
        local t = writeNumber(value)
        if t then return "n" .. t end
    elseif kind == "ends" then
        if value == "straight" or value == "slash" or value == "backslash" then return value end
    elseif kind == "part" then
        if value == true then return "1" end
    elseif kind == "color" then
        if type(value) == "table" then return channels(value, 3, true) end
    elseif kind == "gradient" then
        if type(value) == "table" and type(value.lo) == "table" and type(value.hi) == "table" then
            local lo, hi = channels(value.lo, 3), channels(value.hi, 3)
            if lo and hi then return lo .. "/" .. hi end
        end
    end
end

-- Returns the Lua value, or nil for a malformed value of a known type.
-- A well-formed unknown type returns C.UNKNOWN, kept but never written.
C.UNKNOWN = {}
function C.Unwire(kind, text)
    if #text == 0 or #text > 2048 then return end
    if kind == "toggle" then
        if text == "1" then return true elseif text == "0" then return false end
    elseif kind == "slider" then return readNumber(text)
    elseif kind == "dropdown" then
        local p, rest = sub(text, 1, 1), sub(text, 2)
        if p == "s" then return rest end
        if p == "b" then if rest == "1" then return true elseif rest == "0" then return false end end
        if p == "n" then return readNumber(rest) end
    elseif kind == "ends" then
        if text == "straight" or text == "slash" or text == "backslash" then return text end
    elseif kind == "part" then
        if text == "1" then return true end
    elseif kind == "color" then return readChannels(text, true)
    elseif kind == "gradient" then
        local lo, hi = text:match("^([^/]*)/([^/]*)$")
        lo, hi = lo and readChannels(lo), hi and readChannels(hi)
        if lo and hi then return { lo = lo, hi = hi } end
    elseif find(kind, "^%a+$") and #kind <= 24 then return C.UNKNOWN
    end
end

-- Body: header, then one record per setting, sorted by scope, window, path.
--   <version> <api> <title> <creator> <remix of>
--   <scope> <window> <path> <type> <value>

local function before(a, b)
    if a.scope ~= b.scope then return a.scope < b.scope end
    if a.window ~= b.window then return a.window < b.window end
    return a.path < b.path
end

-- A part line names one component the code covers: scope "@", the
-- component id as its path, type "part", value 1.
local function windowOK(scope, window, path)
    if scope == "@" then return window == "-" and find(path, "^%a+/[^/]*/%a+$") ~= nil end
    if window == "-" then
        return scope ~= "InfoPanel" or not (find(path, "^meter%.") or find(path, "^threat%.")
            or find(path, "^meters%.windows%."))
    end
    if scope ~= "InfoPanel" then return false end
    if window == "main" or window == "threat" then
        return not (find(path, "^meter%.") or find(path, "^threat%.") or find(path, "^meters%.windows%."))
    end
    local kind, n = window:match("^(%a+)#([1-9]%d?%d?%d?)$")
    return (kind == "meter" or kind == "summary" or kind == "threat") and n ~= nil
end

-- head = { api, title, by, remix }. records = { {scope, window, path, type, value} },
-- value as a Lua value. Returns the code, or nil and a reason.
function C.Encode(head, records)
    if #records == 0 then return fail("Nothing to share.") end
    if #records > C.ROW_LIMIT then return fail("Too many settings for one code.") end
    local title, by, remix = head.title or "", head.by or "", head.remix or ""
    if not displayOK(title, 80) or not displayOK(by, 64) or not displayOK(remix, 64) then
        return fail("Use plain text without chat codes for the name.")
    end
    local api = head.api or ""
    if not find(api, "^%d+%.%d+$") then return fail("Unknown Daylight API version.") end
    local rows = {}
    for i, r in ipairs(records) do
        local window = r.window or "-"
        local wire = C.Wire(r.type, r.value)
        if not wire or not utf8ok(wire) or #wire > 2048 then return fail("A setting has an unshareable value.") end
        if not utf8ok(r.scope) or #r.scope == 0 or #r.scope > 128 or not utf8ok(r.path) or #r.path == 0
            or #r.path > 512 or not windowOK(r.scope, window, r.path) then
            return fail("A setting has an unshareable address.")
        end
        rows[i] = { scope = r.scope, window = window, path = r.path, line =
            r.scope .. "\t" .. window .. "\t" .. r.path .. "\t" .. r.type .. "\t" .. wire }
    end
    table.sort(rows, before)
    local lines = { C.VERSION .. "\t" .. api .. "\t" .. title .. "\t" .. by .. "\t" .. remix }
    for i, r in ipairs(rows) do
        if i > 1 and not before(rows[i - 1], r) then return fail("A setting appears twice.") end
        lines[#lines + 1] = r.line
    end
    local body = table.concat(lines, "\n")
    if #body > C.BODY_LIMIT then return fail("Too many settings for one code.") end
    local packed = C.Deflate(body)
    if not packed then return fail("This WoW client cannot make Snippet codes.") end
    if #packed > C.PACKED_LIMIT then return fail("Too many settings for one code.") end
    return "SNP." .. C.ToBase64(packed) .. "." .. C.CRC(body)
end

local function fields(line, count)
    local out, at = {}, 1
    for _ = 1, count - 1 do
        local tab = find(line, "\t", at, true)
        if not tab then return end
        out[#out + 1] = sub(line, at, tab - 1)
        at = tab + 1
    end
    local last = sub(line, at)
    if find(last, "\t", 1, true) then return end
    out[#out + 1] = last
    return out
end

-- Tell a pasted Snippet code from anything else, before any work.
function C.Kind(text)
    if type(text) ~= "string" then return end
    text = text:match("^[ \t\r\n]*(.-)[ \t\r\n]*$")
    if sub(text, 1, 4) == "SNP." then return "snippet" end
    if find(text, "^SNP%d*%.") then return "newer" end
    if sub(text, 1, 6) == "!DUI1_" then return "profile" end
    if sub(text, 1, 9) == "!DUICDM1_" then return "cooldowns" end
end

-- Returns head, records, or nil and a reason. Each record's value is a Lua
-- value, or C.UNKNOWN for a newer row type.
function C.Decode(text)
    if type(text) ~= "string" or #text > C.PASTE_LIMIT then return fail("This code is too long.") end
    text = text:match("^[ \t\r\n]*(.-)[ \t\r\n]*$")
    local kind = C.Kind(text)
    if kind == "newer" then return fail("This code needs a newer version of Snippets.") end
    if kind ~= "snippet" then return fail("Not a Snippet code.") end
    local packet, crc = text:match("^SNP%.([A-Za-z0-9+/]+=?=?)%.(%x%x%x%x%x%x%x%x)$")
    if not packet or find(crc, "%u") then return fail("Damaged code. Copy it again.") end
    if #packet / 4 * 3 > C.PACKED_LIMIT + 3 then return fail("This code is too long.") end
    local packed, why = C.FromBase64(packet)
    if not packed then return fail(why) end
    if #packed > C.PACKED_LIMIT then return fail("This code is too long.") end
    local body = C.Inflate(packed)
    if not body then return fail("Damaged code. Copy it again.") end
    if #body > C.BODY_LIMIT then return fail("This code is too long.") end
    if C.CRC(body) ~= crc then return fail("Damaged code. Copy it again.") end
    local lines, at = {}, 1
    while true do
        local nl = find(body, "\n", at, true)
        lines[#lines + 1] = sub(body, at, (nl or 0) - 1)
        if not nl then break end
        at = nl + 1
        if #lines > C.ROW_LIMIT + 1 then return fail("Too many settings in this code.") end
    end
    if #lines < 2 then return fail("This code has no settings.") end
    local h = fields(lines[1], 5)
    if not h then return fail("Damaged code.") end
    if h[1] ~= C.VERSION then return fail("This code needs a newer version of Snippets.") end
    if not find(h[2], "^1%.%d+$") then return fail("This code needs a newer version of Snippets.") end
    if not displayOK(h[3], 80) or not displayOK(h[4], 64) or not displayOK(h[5], 64) then
        return fail("Damaged code.")
    end
    local head = { api = h[2], title = h[3], by = h[4] ~= "" and h[4] or nil, remix = h[5] ~= "" and h[5] or nil }
    local records, previous, slots = {}, nil, {}
    for i = 2, #lines do
        local f = fields(lines[i], 5)
        if not f then return fail("Damaged code.") end
        local r = { scope = f[1], window = f[2], path = f[3], type = f[4] }
        for k = 1, 5 do if not utf8ok(f[k]) then return fail("Damaged code.") end end
        if #r.scope == 0 or #r.scope > 128 or #r.path == 0 or #r.path > 512
            or not windowOK(r.scope, r.window, r.path) then return fail("Damaged code.") end
        if previous and not before(previous, r) then return fail("Damaged code.") end
        local wk, wn = r.window:match("^(%a+)#(%d+)$")
        if wk then
            slots[wk] = slots[wk] or {}
            slots[wk][tonumber(wn)] = true
        end
        if not (find(r.type, "^%a+$") and #r.type <= 24) or (r.scope == "@") ~= (r.type == "part") then
            return fail("Damaged code.")
        end
        r.value = C.Unwire(r.type, f[5])
        if r.value == nil then return fail("Damaged code.") end
        records[#records + 1] = r
        previous = r
    end
    for _, ids in pairs(slots) do
        local n = 0
        for _ in pairs(ids) do n = n + 1 end
        for k = 1, n do if not ids[k] then return fail("Damaged code.") end end
    end
    return head, records
end

return C
