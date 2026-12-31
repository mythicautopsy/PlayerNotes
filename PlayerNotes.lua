-- PlayerNotes: rate players with an icon + short note, get reminded when you group with them again.
local ADDON = ...
local PREFIX = "|cff33ccffPlayerNotes|r: "

---------------------------------------------------------------------------
-- Ratings
---------------------------------------------------------------------------
local RATINGS = {
    [1]  = { label = "Good", icon = "Interface\\RaidFrame\\ReadyCheck-Ready",    color = "|cff40ff40" },
    [-1] = { label = "Bad",  icon = "Interface\\RaidFrame\\ReadyCheck-NotReady", color = "|cffff4040" },
}
local ORDER = { 1, -1 } -- good or bad; there's no neutral rating
local MAX_NOTE = 150
local ADDON_ICON = "Interface\\Icons\\INV_Misc_Note_01"

local function Icon(r, size)
    return "|T" .. RATINGS[r].icon .. ":" .. (size or 14) .. "|t"
end

local function Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. msg)
end

-- Midnight (12.x) can hand addons "secret" values in some contexts; never use them as keys.
local function IsSecret(v)
    return issecretvalue and v ~= nil and issecretvalue(v)
end

---------------------------------------------------------------------------
-- Name handling: every player is stored under a lowercase "name-realm" key
---------------------------------------------------------------------------
local function NormRealm(realm)
    if not realm or realm == "" then
        realm = GetNormalizedRealmName() or GetRealmName() or ""
    end
    return (realm:gsub("[%s%-]", ""))
end

local function MakeKey(name, realm)
    local r = NormRealm(realm)
    return strlower(name .. "-" .. r), name .. "-" .. r
end

local function UnitKey(unit)
    if not unit or IsSecret(unit) or not UnitExists(unit) or not UnitIsPlayer(unit) then return end
    local name, realm = UnitName(unit)
    if not name or IsSecret(name) or IsSecret(realm) or name == UNKNOWNOBJECT or name == "" then return end
    return MakeKey(name, realm)
end

local function KeyFromText(text, server)
    if not text or IsSecret(text) then return end
    text = strtrim(text)
    if text == "" then return end
    local name, realm = text:match("^([^%-]+)%-(.+)$")
    name = name or text
    realm = realm or server
    return MakeKey(name, realm)
end

local function ColorName(display, class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c and c.colorStr then
        return "|c" .. c.colorStr .. display .. "|r"
    end
    return display
end

---------------------------------------------------------------------------
-- Data
---------------------------------------------------------------------------
local function GetEntry(key)
    return PlayerNotesDB.players[key]
end

local function SetEntry(key, display, rating, note)
    local e = PlayerNotesDB.players[key] or {}
    e.name = e.name or display
    e.rating = rating
    e.note = strtrim(note or ""):sub(1, MAX_NOTE)
    e.updated = time()
    PlayerNotesDB.players[key] = e
end

local function DeleteEntry(key)
    PlayerNotesDB.players[key] = nil
end

local function SafeVal(v)
    if IsSecret(v) then return nil end
    return v
end

-- Store/refresh level, class, race, guild, last seen. Creates a record only when
-- create is true (grouping with "track everyone" on); otherwise updates existing ones.
local function RecordUnit(unit, countGroup, create)
    local key, display = UnitKey(unit)
    if not key then return end
    local e = PlayerNotesDB.players[key]
    if not e then
        if not create then return end
        e = { name = display }
        PlayerNotesDB.players[key] = e
    end
    local lvl = SafeVal(UnitLevel(unit))
    if lvl and lvl > 0 then e.level = lvl end
    local className, classFile = UnitClass(unit)
    className, classFile = SafeVal(className), SafeVal(classFile)
    if classFile then e.className, e.classFile = className, classFile end
    local race = SafeVal(UnitRace(unit))
    if race then e.race = race end
    local guild = SafeVal(GetGuildInfo(unit))
    if guild and guild ~= "" then e.guild = guild end
    e.lastSeen = time()
    local zone = SafeVal(GetRealZoneText())
    if zone and zone ~= "" then e.lastZone = zone end
    if countGroup then e.timesGrouped = (e.timesGrouped or 0) + 1 end
end

local function InfoText(e)
    local parts = {}
    if e.level then parts[#parts + 1] = "Level " .. e.level end
    if e.race then parts[#parts + 1] = e.race end
    if e.className then parts[#parts + 1] = e.className end
    local txt = table.concat(parts, " ")
    if e.guild then txt = txt .. (txt ~= "" and " " or "") .. "<" .. e.guild .. ">" end
    return txt
end

local function SeenText(e)
    local parts = {}
    if e.timesGrouped and e.timesGrouped > 0 then
        parts[#parts + 1] = "Grouped " .. e.timesGrouped .. "x"
    end
    if e.lastSeen then
        parts[#parts + 1] = "last seen " .. date("%d %b %Y", e.lastSeen) .. (e.lastZone and (" in " .. e.lastZone) or "")
    end
    return table.concat(parts, ", ")
end

-- Dungeon history: newest first, last MAX_RUNS kept per player.
local MAX_RUNS = 15

local function AddRun(key, r)
    local e = r and PlayerNotesDB.players[key]
    if not e then return end
    e.runs = e.runs or {}
    local last = e.runs[1]
    -- same dungeon within 2 hours = same run (e.g. rated mid-run, then finished)
    if last and last.d == r.d and math.abs(last.t - r.t) < 7200 then
        last.bosses = math.max(last.bosses or 0, r.bosses or 0)
        return
    end
    table.insert(e.runs, 1, { d = r.d, t = r.t, bosses = r.bosses })
    while #e.runs > MAX_RUNS do table.remove(e.runs) end
end

local function RunLine(r)
    local txt = r.d .. " |cff888888" .. date("%d %b %Y", r.t)
    if r.bosses and r.bosses > 0 then txt = txt .. ", " .. r.bosses .. " boss" .. (r.bosses > 1 and "es" or "") end
    return txt .. "|r"
end

local function LastRunText(e)
    local r = e.runs and e.runs[1]
    if not r then return "" end
    local count = #e.runs
    return "Last run: " .. RunLine(r) .. (count > 1 and (" |cff888888(" .. count .. " runs together)|r") or "")
end

local function EntryText(e)
    if not e.rating then
        return "|cff888888No rating yet|r"
    end
    local rt = RATINGS[e.rating]
    local txt = Icon(e.rating) .. " " .. rt.color .. rt.label .. "|r"
    if e.note and e.note ~= "" then
        txt = txt .. ": |cffffffff" .. e.note .. "|r"
    end
    if e.updated then
        txt = txt .. " |cff888888(" .. date("%d %b %Y", e.updated) .. ")|r"
    end
    return txt
end

---------------------------------------------------------------------------
-- Group helpers
---------------------------------------------------------------------------
-- Friends (character or Battle.net) and guildmates: kept out of the rating window,
-- tooltips and reminders. Checked by name against a cached list of your guild
-- roster and friends (works even when unit-based checks are blocked), plus a
-- guild-name comparison and the unit checks as backups.
local social = { keys = {}, dirty = true, guild = nil }

local PurgeGuildmates -- defined below
local NotifyDataChanged = function() end -- set to RefreshList once the list exists
local function RebuildSocial()
    social.dirty = false
    social.builtAt = GetTime()
    wipe(social.keys)
    social.guild = SafeVal((GetGuildInfo("player")))
    pcall(function()
        if IsInGuild() and GetNumGuildMembers and GetGuildRosterInfo then
            for i = 1, GetNumGuildMembers() do
                local fullName = GetGuildRosterInfo(i)
                local key = fullName and KeyFromText(fullName)
                if key then social.keys[key] = "guild" end
            end
        end
    end)
    pcall(function()
        if C_FriendList and C_FriendList.GetNumFriends then
            for i = 1, C_FriendList.GetNumFriends() do
                local info = C_FriendList.GetFriendInfoByIndex(i)
                local key = info and info.name and KeyFromText(info.name)
                if key then social.keys[key] = "friend" end
            end
        end
    end)
    pcall(function()
        if BNGetNumFriends and C_BattleNet and C_BattleNet.GetFriendNumGameAccounts then
            for i = 1, BNGetNumFriends() do
                for j = 1, C_BattleNet.GetFriendNumGameAccounts(i) do
                    local g = C_BattleNet.GetFriendGameAccountInfo(i, j)
                    local name, realm = g and SafeVal(g.characterName), g and SafeVal(g.realmName)
                    if name and name ~= "" then
                        social.keys[(MakeKey(name, realm))] = "bnet"
                    end
                end
            end
        end
    end)
    if not social.purgeQueued and (next(social.keys) or social.guild) then
        social.purgeQueued = true
        C_Timer.After(1, function() social.purgeQueued = false; PurgeGuildmates() end)
    end
end

-- Guildmates aren't kept in PlayerNotes: remove them (and anything shared about
-- them) whenever the guild roster is read, so people who join your guild drop out too.
PurgeGuildmates = function()
    -- a guildmate = on your guild roster, OR their saved guild is your guild
    -- (the saved guild catches anyone the roster lookup misses)
    local myGuild = SafeVal((GetGuildInfo("player"))) or social.guild
    if myGuild == "" then myGuild = nil end
    local removed = 0
    for k, e in pairs(PlayerNotesDB.players) do
        if social.keys[k] == "guild" or (myGuild and e.guild == myGuild) then
            PlayerNotesDB.players[k] = nil
            removed = removed + 1
        end
    end
    for k, g in pairs(PlayerNotesDB.guild or {}) do
        if social.keys[k] == "guild" or (myGuild and g.info and g.info.guild == myGuild) then
            PlayerNotesDB.guild[k] = nil
        end
    end
    if removed > 0 then
        Print("Removed " .. removed .. " guildmate(s) from your notes. Guildmates aren't kept in PlayerNotes.")
        NotifyDataChanged()
    end
end

local function RequestSocialData()
    pcall(function()
        if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster()
        elseif GuildRoster then GuildRoster() end
    end)
    pcall(function()
        if C_FriendList and C_FriendList.ShowFriends then C_FriendList.ShowFriends() end
    end)
    social.dirty = true
end

-- Returns "guild", "friend" or "bnet" (why they count), or nil.
local function SocialReason(unit)
    if not unit or IsSecret(unit) then return nil end
    if social.dirty then RebuildSocial() end
    local key = UnitKey(unit)
    if key and social.keys[key] then return social.keys[key] end
    local ok, reason = pcall(function()
        local theirGuild = SafeVal((GetGuildInfo(unit)))
        if theirGuild and social.guild and theirGuild == social.guild then return "guild" end
        if UnitIsInMyGuild and UnitIsInMyGuild(unit) == true then return "guild" end
        local guid = SafeVal(UnitGUID(unit))
        if not guid then return nil end
        if C_FriendList and C_FriendList.IsFriend and C_FriendList.IsFriend(guid) == true then return "friend" end
        if C_BattleNet and C_BattleNet.GetAccountInfoByGUID then
            local info = C_BattleNet.GetAccountInfoByGUID(guid)
            if info and info.isFriend == true then return "bnet" end
        end
        return nil
    end)
    return ok and reason or nil
end

local function IsFriendOrGuildmate(unit)
    return SocialReason(unit) ~= nil
end

local function GetGroupMembers()
    local list = {}
    local prefix, n
    if IsInRaid() then
        prefix, n = "raid", GetNumGroupMembers()
    else
        prefix, n = "party", GetNumSubgroupMembers()
    end
    for i = 1, n do
        local unit = prefix .. i
        if not UnitIsUnit(unit, "player") then
            local key, display = UnitKey(unit)
            if key then
                local _, class = UnitClass(unit)
                local reason = SocialReason(unit)
                list[#list + 1] = { key = key, display = display, class = class, unit = unit,
                                    friend = reason ~= nil, guildmate = reason == "guild" }
            end
        end
    end
    return list
end

---------------------------------------------------------------------------
-- Guild database (on by default): one combined database shared by every
-- guildmate running PlayerNotes. There's no server, so each copy keeps the
-- whole database and copies pass along everything they know: ratings (with who
-- gave them), shared notes, and player details (level, race, class, guild, last
-- seen) for rated players. You can catch up from any guildmate who is online.
---------------------------------------------------------------------------
-- Messages (addon prefix "PlayerNotes", version 2):
--   H~2~<newest>                      hello: newest local change time ("at")
--   Q~2~<since>                       "send me everything you stored after <since>" (whisper)
--   B~2~Rater-Realm~Name-Realm,r,t^.. ratings given by Rater
--   N~2~Rater-Realm~Name-Realm~t~note note for that rating
--   I~2~Name-Realm~lvl~CLASS~race~guild~seen   player details
--   D~2~Rater-Realm~Name-Realm~t      Rater deleted their rating
-- "t" is when the rater made the rating; "at" is when *this* copy stored it, so
-- each guildmate can ask "what's new since last time" on the sender's own clock.
-- Received data: PlayerNotesDB.guild[key] = { name, by = { [raterKey] = { r, t, n, who, at } },
--                                             info = { level, classFile, race, guild, seen, at } }
-- Accepted only from people in your guild roster. Nothing is sent in instances or
-- in combat (Midnight restricts addon messages there): it queues until you're out.
local COMM_PREFIX = "PlayerNotes"
local COMM_VERSION = "2"
local OnGuildDataChanged = function() end -- set to RefreshList once the list exists

local share = { queue = {}, ticker = nil, backoffUntil = 0, helloReplied = {}, lastSyncAt = nil }

local function ShareOn()
    return PlayerNotesDB.settings.share and IsInGuild()
end

-- New ratings share their note unless you untick it; notes written before
-- sharing existed were marked private when you updated (shareNote = false).
local function ShouldShareNote(e)
    if e.shareNote == nil then return PlayerNotesDB.settings.shareNotesDefault end
    return e.shareNote == true
end

local function Clean(text, max)
    return ((tostring(text or "")):gsub("[~%^|\r\n,]", " ")):sub(1, max or MAX_NOTE)
end

local function IsGuildKey(key)
    if not key then return false end
    if social.dirty then RebuildSocial() end
    if social.keys[key] == "guild" then return true end
    local e = PlayerNotesDB.players[key]
    if e and e.guild and social.guild and e.guild == social.guild then return true end
    -- not found: the roster may be out of date (e.g. they just joined), so re-read it
    if not social.builtAt or GetTime() - social.builtAt > 30 then
        RequestSocialData()
        RebuildSocial()
        return social.keys[key] == "guild"
    end
    return false
end

local function MyKey()
    return (UnitKey("player"))
end

local function MyName()
    local _, display = UnitKey("player")
    return display
end

local function CanSendNow()
    if InCombatLockdown() then return false end
    if IsInInstance() then return false end
    return GetTime() >= share.backoffUntil
end

local function SendTick()
    if #share.queue == 0 then
        if share.ticker then share.ticker:Cancel(); share.ticker = nil end
        return
    end
    if not CanSendNow() then return end
    local item = share.queue[1]
    local ok, res = pcall(C_ChatInfo.SendAddonMessage, COMM_PREFIX, item.msg, item.chan, item.target)
    -- Success is 0 (or true/nil on older clients); anything else = throttled or refused
    if ok and (res == nil or res == true or res == 0) then
        table.remove(share.queue, 1)
    else
        item.tries = (item.tries or 0) + 1
        if item.tries > 5 then table.remove(share.queue, 1) end
        share.backoffUntil = GetTime() + 5
    end
end

local function Enqueue(msg, chan, target)
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return end
    share.queue[#share.queue + 1] = { msg = msg, chan = chan, target = target }
    if not share.ticker then share.ticker = C_Timer.NewTicker(0.75, SendTick) end
end

local function GuildEntry(key, create, display)
    local g = PlayerNotesDB.guild[key]
    if not g and create then
        g = { name = display, by = {} }
        PlayerNotesDB.guild[key] = g
    end
    return g
end

-- Your own details for a player count as shared details when you've rated them.
local function OwnInfoRecord(e)
    if not e or not RATINGS[e.rating or 0] then return nil end
    if not (e.level or e.classFile or e.guild) then return nil end
    return { level = e.level, classFile = e.classFile, race = e.race, guild = e.guild,
             seen = e.lastSeen or e.updated or 0, at = e.lastSeen or e.updated or 0 }
end

-- Everything this copy knows that was stored after `since`, ready to send.
-- Returns ratings grouped by rater, notes, details and deletions.
local function CollectSince(since, exceptKey)
    local byRater, notes, infos, dels = {}, {}, {}, {}
    local me, myName = MyKey(), MyName()
    local function addRating(raterName, display, r, t)
        byRater[raterName] = byRater[raterName] or {}
        table.insert(byRater[raterName], display .. "," .. r .. "," .. t)
    end
    for k, e in pairs(PlayerNotesDB.players) do
        if e.rating and not IsGuildKey(k) then
            local display = e.name or k
            if (e.updated or 0) > since then
                addRating(myName, display, e.rating, e.updated or 0)
                if ShouldShareNote(e) and e.note and e.note ~= "" then
                    notes[#notes + 1] = { myName, display, e.updated or 0, e.note }
                end
            end
            local info = OwnInfoRecord(e)
            if info and info.at > since then infos[k] = { display, info } end
        end
    end
    for k, g in pairs(PlayerNotesDB.guild) do
        if not IsGuildKey(k) then
            for raterKey, rec in pairs(g.by) do
                if (rec.at or 0) > since and raterKey ~= exceptKey and raterKey ~= me then
                    addRating(rec.who or raterKey, g.name or k, rec.r, rec.t)
                    if rec.n and rec.n ~= "" then notes[#notes + 1] = { rec.who or raterKey, g.name or k, rec.t, rec.n } end
                end
            end
            if g.info and (g.info.at or 0) > since then
                local mine = infos[k]
                if not mine or (g.info.seen or 0) > (mine[2].seen or 0) then infos[k] = { g.name or k, g.info } end
            end
        end
    end
    for k, t in pairs(PlayerNotesDB.deleted or {}) do
        if t > since then dels[#dels + 1] = { myName, k, t } end
    end
    for id, d in pairs(PlayerNotesDB.guildDeleted or {}) do
        if (d.at or 0) > since and d.raterKey ~= exceptKey then dels[#dels + 1] = { d.who, d.key, d.t } end
    end
    return byRater, notes, infos, dels
end

local function SendCollected(byRater, notes, infos, dels, chan, target)
    for raterName, parts in pairs(byRater) do
        local prefix = "B~" .. COMM_VERSION .. "~" .. raterName .. "~"
        local buf, len = {}, #prefix
        for _, part in ipairs(parts) do
            if len + #part + 1 > 250 then
                Enqueue(prefix .. table.concat(buf, "^"), chan, target)
                buf, len = {}, #prefix
            end
            buf[#buf + 1] = part
            len = len + #part + 1
        end
        if #buf > 0 then Enqueue(prefix .. table.concat(buf, "^"), chan, target) end
    end
    for _, n in ipairs(notes) do
        Enqueue(("N~%s~%s~%s~%d~%s"):format(COMM_VERSION, n[1], n[2], n[3], Clean(n[4])), chan, target)
    end
    for _, item in pairs(infos) do
        local i = item[2]
        Enqueue(("I~%s~%s~%s~%s~%s~%s~%d"):format(COMM_VERSION, item[1], i.level or 0, Clean(i.classFile, 20),
            Clean(i.race, 24), Clean(i.guild, 40), i.seen or 0), chan, target)
    end
    for _, d in ipairs(dels) do
        Enqueue(("D~%s~%s~%s~%d"):format(COMM_VERSION, d[1], d[2], d[3]), chan, target)
    end
end

local function NewestAt()
    local newest = 0
    local function bump(v) if v and v > newest then newest = v end end
    for k, e in pairs(PlayerNotesDB.players) do
        if e.rating and not IsGuildKey(k) then
            bump(e.updated)
            local info = OwnInfoRecord(e)
            if info then bump(info.at) end
        end
    end
    for _, g in pairs(PlayerNotesDB.guild) do
        for _, rec in pairs(g.by) do bump(rec.at) end
        if g.info then bump(g.info.at) end
    end
    for _, t in pairs(PlayerNotesDB.deleted or {}) do bump(t) end
    for _, d in pairs(PlayerNotesDB.guildDeleted or {}) do bump(d.at) end
    return newest
end

local function SendHello(chan, target)
    Enqueue("H~" .. COMM_VERSION .. "~" .. NewestAt(), chan, target)
end

local function StartSync(force)
    if not ShareOn() then return end
    if not force and share.lastSyncAt and GetTime() - share.lastSyncAt < 1800 then return end
    share.lastSyncAt = GetTime()
    RequestSocialData()
    SendHello("GUILD")
end

-- Called after you save one of your ratings: tell online guildmates right away
local function ShareRating(key)
    if not ShareOn() or IsGuildKey(key) then return end
    local e = GetEntry(key)
    if not (e and e.rating) then return end
    if PlayerNotesDB.deleted then PlayerNotesDB.deleted[key] = nil end
    local display, myName = e.name or key, MyName()
    local byRater = { [myName] = { display .. "," .. e.rating .. "," .. (e.updated or 0) } }
    local notes = {}
    if ShouldShareNote(e) and e.note and e.note ~= "" then notes[1] = { myName, display, e.updated or 0, e.note } end
    local infos = {}
    local info = OwnInfoRecord(e)
    if info then infos[key] = { display, info } end
    SendCollected(byRater, notes, infos, {}, "GUILD")
end

local function ShareDelete(key, display)
    PlayerNotesDB.deleted = PlayerNotesDB.deleted or {}
    PlayerNotesDB.deleted[key] = time()
    if not ShareOn() or IsGuildKey(key) then return end
    Enqueue(("D~%s~%s~%s~%d"):format(COMM_VERSION, MyName(), display or key, time()), "GUILD")
end

local function StoreRating(raterKey, raterName, display, r, t)
    local key, disp = KeyFromText(display)
    if not key or key == MyKey() or IsGuildKey(key) then return false end
    if not RATINGS[r] or not t or t <= 0 or t > time() + 86400 then return false end
    local tomb = PlayerNotesDB.guildDeleted[key .. "|" .. raterKey]
    if tomb and tomb.t >= t then return false end
    local g = GuildEntry(key, true, disp)
    local old = g.by[raterKey]
    if old and old.t >= t then return false end
    g.by[raterKey] = { r = r, t = t, who = raterName, at = time() } -- note (if any) follows in an N message
    return true
end

local function StoreInfo(display, level, classFile, race, guild, seen)
    local key, disp = KeyFromText(display)
    if not key or key == MyKey() or IsGuildKey(key) then return false end
    if guild ~= "" and social.guild and guild == social.guild then return false end -- one of ours
    if not seen or seen <= 0 or seen > time() + 86400 then return false end
    local g = GuildEntry(key, true, disp)
    if g.info and (g.info.seen or 0) >= seen then return false end
    g.info = { level = (level and level > 0) and level or nil, classFile = classFile ~= "" and classFile or nil,
               race = race ~= "" and race or nil, guild = guild ~= "" and guild or nil, seen = seen, at = time() }
    return true
end

local OnAddonMessage
OnAddonMessage = function(prefix, text, channel, sender, retried)
    if prefix ~= COMM_PREFIX or not ShareOn() then return end
    if IsSecret(text) or IsSecret(sender) or IsSecret(channel) then return end
    if channel ~= "GUILD" and channel ~= "WHISPER" then return end
    local senderKey = KeyFromText(sender)
    if not senderKey or senderKey == MyKey() then return end
    if channel == "WHISPER" and not IsGuildKey(senderKey) then -- guild members only
        if not retried then
            -- maybe they just joined: refresh the roster and try this message once more
            RequestSocialData()
            C_Timer.After(5, function() pcall(OnAddonMessage, prefix, text, channel, sender, true) end)
        end
        return
    end

    local kind, ver, rest = text:match("^(%a)~(%d+)~(.*)$")
    if not kind or ver ~= COMM_VERSION then return end
    local changed = false

    if kind == "H" then
        local theirNewest = tonumber(rest) or 0
        local known = PlayerNotesDB.guildNewest[senderKey] or 0
        if theirNewest > known then
            Enqueue("Q~" .. COMM_VERSION .. "~" .. known, "WHISPER", sender)
            PlayerNotesDB.guildNewest[senderKey] = theirNewest
        end
        -- reply with my own hello once in a while so they can catch up from me
        local last = share.helloReplied[senderKey]
        if channel == "GUILD" and (not last or GetTime() - last > 600) then
            share.helloReplied[senderKey] = GetTime()
            C_Timer.After(math.random(1, 8), function() SendHello("WHISPER", sender) end)
        end
    elseif kind == "Q" then
        local since = tonumber(rest) or 0
        local byRater, notes, infos, dels = CollectSince(since, senderKey)
        SendCollected(byRater, notes, infos, dels, "WHISPER", sender)
    elseif kind == "B" then
        local rater, list = rest:match("^([^~]+)~(.*)$")
        local raterKey, raterName = KeyFromText(rater)
        if raterKey and raterKey ~= MyKey() then
            for part in list:gmatch("[^%^]+") do
                local display, r, t = part:match("^([^,]+),(%-?%d),(%d+)$")
                if display and StoreRating(raterKey, raterName, display, tonumber(r), tonumber(t)) then
                    changed = true
                end
            end
        end
    elseif kind == "N" then
        local rater, display, t, note = rest:match("^([^~]+)~([^~]+)~(%d+)~(.*)$")
        local raterKey = rater and KeyFromText(rater)
        local key = display and KeyFromText(display)
        local g = key and GuildEntry(key)
        local rec = g and raterKey and g.by[raterKey]
        if rec and rec.t == tonumber(t) and rec.n ~= Clean(note) then
            rec.n = Clean(note)
            rec.at = time()
            changed = true
        end
    elseif kind == "I" then
        local display, level, classFile, race, guild, seen = rest:match("^([^~]+)~(%d+)~([^~]*)~([^~]*)~([^~]*)~(%d+)$")
        if display and StoreInfo(display, tonumber(level), classFile, race, guild, tonumber(seen)) then
            changed = true
        end
    elseif kind == "D" then
        local rater, display, t = rest:match("^([^~]+)~([^~]+)~(%d+)$")
        local raterKey, raterName
        if rater then raterKey, raterName = KeyFromText(rater) end
        local key = display and KeyFromText(display)
        t = tonumber(t)
        if raterKey and key and raterKey ~= MyKey() then
            local id = key .. "|" .. raterKey
            local tomb = PlayerNotesDB.guildDeleted[id]
            if not tomb or tomb.t < t then
                PlayerNotesDB.guildDeleted[id] = { key = key, raterKey = raterKey, who = raterName, t = t, at = time() }
                local g = GuildEntry(key)
                if g and g.by[raterKey] and g.by[raterKey].t <= t then
                    g.by[raterKey] = nil
                    if not next(g.by) and not g.info then PlayerNotesDB.guild[key] = nil end
                    changed = true
                end
            end
        end
    end
    if changed then OnGuildDataChanged() end
end

-- Guild ratings for a player (everyone's but yours), newest first
local function GuildRatings(key)
    local g = key and PlayerNotesDB.guild[key]
    if not g or not PlayerNotesDB.settings.share then return nil end
    local list, counts = {}, { [1] = 0, [-1] = 0 }
    for _, rec in pairs(g.by) do
        if RATINGS[rec.r] then
            list[#list + 1] = rec
            counts[rec.r] = counts[rec.r] + 1
        end
    end
    if #list == 0 then return nil end
    table.sort(list, function(a, b) return a.t > b.t end)
    return list, counts
end

local function GuildSummaryText(key)
    local list, counts = GuildRatings(key)
    if not list then return "" end
    local parts = {}
    for _, r in ipairs(ORDER) do
        if counts[r] > 0 then parts[#parts + 1] = Icon(r, 12) .. " " .. counts[r] end
    end
    return "|cff33ccffGuild:|r " .. table.concat(parts, "  ")
end

local function GuildLines(key, max)
    local list = GuildRatings(key)
    local lines = {}
    if not list then return lines end
    max = max or 5
    for i = 1, math.min(#list, max) do
        local rec = list[i]
        lines[#lines + 1] = "  " .. Icon(rec.r, 12) .. " " .. (rec.who or "?")
            .. ((rec.n and rec.n ~= "") and (": |cffffffff" .. rec.n .. "|r") or "")
            .. " |cff888888" .. date("%d %b %y", rec.t) .. "|r"
    end
    if #list > max then lines[#lines + 1] = "  |cff888888...and " .. (#list - max) .. " more|r" end
    return lines
end

local function ClassName(classFile)
    if not classFile then return nil end
    local names = LOCALIZED_CLASS_NAMES_MALE
    return (type(names) == "table" and names[classFile]) or (classFile:sub(1, 1) .. classFile:sub(2):lower())
end

-- One player's record from the guild database merged with your own: your data
-- wins, gaps are filled from the newest details a guildmate shared.
local function GuildView(key)
    local own = PlayerNotesDB.players[key]
    local g = PlayerNotesDB.settings.share and PlayerNotesDB.guild[key]
    if not g then return own end
    local info = g.info or {}
    local v = setmetatable({}, { __index = own or {} })
    v.name = (own and own.name) or g.name
    v.level = (own and own.level) or info.level
    v.classFile = (own and own.classFile) or info.classFile
    v.className = (own and own.className) or ClassName(info.classFile)
    v.race = (own and own.race) or info.race
    v.guild = (own and own.guild) or info.guild
    v.lastSeen = math.max((own and own.lastSeen) or 0, info.seen or 0)
    if v.lastSeen == 0 then v.lastSeen = nil end
    return v
end

---------------------------------------------------------------------------
-- UI: icon picker (shared by editor + feedback window)
---------------------------------------------------------------------------
local function CreateRatingPicker(parent, size)
    local picker = { buttons = {}, value = nil }

    function picker:Set(v)
        self.value = v
        for _, b in ipairs(self.buttons) do
            local tex = b:GetNormalTexture()
            if v == nil then
                b:SetAlpha(0.6); tex:SetDesaturated(false)
            elseif b.rating == v then
                b:SetAlpha(1); tex:SetDesaturated(false)
            else
                b:SetAlpha(0.25); tex:SetDesaturated(true)
            end
        end
    end

    local prev
    for _, r in ipairs(ORDER) do
        local b = CreateFrame("Button", nil, parent)
        b:SetSize(size, size)
        b:SetNormalTexture(RATINGS[r].icon)
        b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        b.rating = r
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) end
        b:SetScript("OnClick", function()
            picker:Set(picker.value ~= r and r or nil)
        end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(RATINGS[r].label)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", GameTooltip_Hide)
        picker.buttons[#picker.buttons + 1] = b
        prev = b
    end

    function picker:SetPoint(...)
        self.buttons[1]:SetPoint(...)
    end
    function picker:Last()
        return self.buttons[#self.buttons]
    end

    picker:Set(nil)
    return picker
end

local function MakeWindow(name, w, h, title)
    local f = CreateFrame("Frame", name, UIParent, "BasicFrameTemplateWithInset")
    f:SetSize(w, h)
    f:SetPoint("CENTER", 0, 120)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    local t = f.TitleText or f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    if not f.TitleText then t:SetPoint("TOP", 0, -5) end
    t:SetText(title)
    tinsert(UISpecialFrames, name) -- Esc closes it
    f:Hide()
    return f
end

local function MakeEditBox(parent, width)
    local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    e:SetSize(width, 20)
    e:SetAutoFocus(false)
    e:SetMaxLetters(MAX_NOTE)
    e:SetScript("OnEscapePressed", e.ClearFocus)
    return e
end

local function MakeButton(parent, text, width)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width or 80, 22)
    b:SetText(text)
    return b
end

---------------------------------------------------------------------------
-- UI: single-player editor
---------------------------------------------------------------------------
local editor
local list -- notes list window (created further down)

local function RefreshList()
    if list and list:IsShown() then list:Refresh() end
end
OnGuildDataChanged = RefreshList
NotifyDataChanged = RefreshList

local function CreateEditor()
    local f = MakeWindow("PlayerNotesEditor", 360, 300, "Player Note")

    f.nameText = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    f.nameText:SetPoint("TOP", 0, -32)

    f.infoText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.infoText:SetPoint("TOP", f.nameText, "BOTTOM", 0, -4)
    f.seenText = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.seenText:SetPoint("TOP", f.infoText, "BOTTOM", 0, -2)
    f.runText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.runText:SetPoint("TOP", f.seenText, "BOTTOM", 0, -2)
    f.runText:SetWidth(320)
    f.runText:SetWordWrap(false)

    f.picker = CreateRatingPicker(f, 28)
    f.picker:SetPoint("TOP", f.runText, "BOTTOM", -16, -8) -- two 28px buttons, centred

    f.edit = MakeEditBox(f, 290)
    f.edit:SetPoint("TOP", 0, -150)

    f.shareCheck = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    f.shareCheck:SetSize(24, 24)
    f.shareCheck:SetPoint("TOPLEFT", f.edit, "BOTTOMLEFT", -8, -2)
    f.shareLabel = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.shareLabel:SetPoint("LEFT", f.shareCheck, "RIGHT", 2, 0)
    f.shareLabel:SetText("Share my note with guild (the rating is shared either way)")

    f.guildText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.guildText:SetPoint("TOPLEFT", f.shareCheck, "BOTTOMLEFT", 8, -2)
    f.guildText:SetWidth(320)
    f.guildText:SetJustifyH("LEFT")

    f.save = MakeButton(f, "Save")
    f.save:SetPoint("BOTTOMRIGHT", -12, 10)
    f.delete = MakeButton(f, "Delete")
    f.delete:SetPoint("BOTTOMLEFT", 12, 10)

    local function Save()
        if f.picker.value == nil then
            Print("Pick good or bad first.")
            return
        end
        SetEntry(f.key, f.display, f.picker.value, f.edit:GetText())
        GetEntry(f.key).shareNote = f.shareCheck:GetChecked() and true or false
        if f.unit and UnitKey(f.unit) == f.key then RecordUnit(f.unit, false, false) end
        ShareRating(f.key)
        Print("Saved " .. f.display .. " " .. Icon(f.picker.value))
        f:Hide()
        RefreshList()
    end
    f.save:SetScript("OnClick", Save)
    f.edit:SetScript("OnEnterPressed", Save)
    f.delete:SetScript("OnClick", function()
        local had = GetEntry(f.key)
        DeleteEntry(f.key)
        if had and had.rating then ShareDelete(f.key, f.display) end
        Print("Deleted note for " .. f.display)
        f:Hide()
        RefreshList()
    end)
    return f
end

local function OpenEditor(key, display, unit)
    if not key then return end
    if social.dirty then RebuildSocial() end
    if social.keys[key] == "guild" then
        Print((display or "That player") .. " is in your guild. Guildmates aren't kept in PlayerNotes.")
        return
    end
    editor = editor or CreateEditor()
    local e = GetEntry(key)
    if unit and e then RecordUnit(unit, false, false) end
    local view = GuildView(key) -- your data plus details guildmates shared
    editor.key, editor.display, editor.unit = key, (e and e.name) or (view and view.name) or display, unit
    local c = view and view.classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[view.classFile]
    if not c and unit then
        local _, cf = UnitClass(unit)
        c = cf and not IsSecret(cf) and RAID_CLASS_COLORS and RAID_CLASS_COLORS[cf]
    end
    editor.nameText:SetText(editor.display)
    if c then editor.nameText:SetTextColor(c.r, c.g, c.b) else editor.nameText:SetTextColor(1, 0.82, 0) end
    editor.infoText:SetText(view and InfoText(view) or "")
    editor.seenText:SetText(view and SeenText(view) or "")
    editor.runText:SetText(e and LastRunText(e) or "")
    editor.picker:Set(e and e.rating)
    editor.edit:SetText(e and e.note or "")
    editor.delete:SetEnabled(e ~= nil)
    local sharing = ShareOn()
    editor.shareCheck:SetShown(sharing)
    editor.shareLabel:SetShown(sharing)
    if e then editor.shareCheck:SetChecked(ShouldShareNote(e)) else editor.shareCheck:SetChecked(PlayerNotesDB.settings.shareNotesDefault) end
    local gtxt = GuildSummaryText(key)
    if gtxt ~= "" then
        gtxt = gtxt .. "\n" .. table.concat(GuildLines(key, 3), "\n")
    elseif sharing and IsGuildKey(key) then
        gtxt = "|cff888888Guildmate: your rating stays private.|r"
    end
    editor.guildText:SetText(gtxt)
    editor:Show()
end

---------------------------------------------------------------------------
-- UI: post-dungeon feedback window (one row per group member)
---------------------------------------------------------------------------
local feedback
local MAX_ROWS = 8 -- 4 party members plus room for replacements mid-run
local ROW_H = 30

local function CreateFeedback()
    local f = MakeWindow("PlayerNotesFeedback", 470, 0, "Rate your group")

    f.rows = {}
    for i = 1, MAX_ROWS do
        local row = CreateFrame("Frame", nil, f)
        row:SetSize(440, ROW_H)
        row:SetPoint("TOPLEFT", 15, -32 - (i - 1) * ROW_H)

        row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.name:SetPoint("LEFT")
        row.name:SetWidth(135)
        row.name:SetJustifyH("LEFT")
        row.name:SetWordWrap(false)

        row.picker = CreateRatingPicker(row, 22)
        row.picker:SetPoint("LEFT", row.name, "RIGHT", 4, 0)

        row.edit = MakeEditBox(row, 205)
        row.edit:SetPoint("LEFT", row.picker:Last(), "RIGHT", 14, 0)
        row.edit:SetScript("OnEnterPressed", row.edit.ClearFocus)

        f.rows[i] = row
    end

    f.hint = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.hint:SetPoint("BOTTOMLEFT", 16, 16)
    f.hint:SetWidth(270)
    f.hint:SetJustifyH("LEFT")
    f.hint:SetWordWrap(false)
    f.hint:SetText("Only players with an icon selected are saved.")

    f.save = MakeButton(f, "Save")
    f.save:SetPoint("BOTTOMRIGHT", -12, 10)
    f.skip = MakeButton(f, "Skip")
    f.skip:SetPoint("RIGHT", f.save, "LEFT", -6, 0)
    f.skip:SetScript("OnClick", function() f:Hide() end)

    f.save:SetScript("OnClick", function()
        local saved = 0
        for _, row in ipairs(f.rows) do
            if row:IsShown() and row.member and row.picker.value ~= nil then
                SetEntry(row.member.key, row.member.display, row.picker.value, row.edit:GetText())
                AddRun(row.member.key, f.run) -- newly rated players get this run too
                local m = row.member
                if m.unit and UnitKey(m.unit) == m.key then RecordUnit(m.unit, false, false) end -- fill in level/class/guild
                ShareRating(m.key)
                saved = saved + 1
            end
        end
        Print("Saved feedback for " .. saved .. " player(s).")
        f:Hide()
        RefreshList()
    end)
    return f
end

local function ShowFeedback(members, runInfo, manual)
    local skipped = 0
    if members then
        local skipFriends = PlayerNotesDB.settings.skipFriends
        local filtered = {}
        for _, m in ipairs(members) do
            if m.guildmate or (skipFriends and m.friend) then skipped = skipped + 1 else filtered[#filtered + 1] = m end
        end
        if #filtered == 0 and skipped > 0 then
            if manual then
                Print("Everyone in this group is a friend or guildmate, so there's no one to rate. Type /pn friends to include them.")
            end
            return
        end
        members = filtered
    end
    if not members or #members == 0 then
        Print("No group members to rate.")
        return
    end
    feedback = feedback or CreateFeedback()
    feedback.run = runInfo
    if skipped > 0 then
        feedback.hint:SetText(skipped .. " friend(s) or guildmate(s) hidden")
    else
        feedback.hint:SetText("Only players with an icon selected are saved.")
    end
    local title = feedback.TitleText
    if title then
        title:SetText(runInfo and ("Rate your group: " .. runInfo.d) or "Rate your group")
    end
    local shown = math.min(#members, MAX_ROWS)
    for i, row in ipairs(feedback.rows) do
        local m = members[i]
        if i <= shown and m then
            local e = GetEntry(m.key)
            row.member = m
            row.name:SetText(ColorName(m.display, m.class))
            row.picker:Set(e and e.rating)
            row.edit:SetText(e and e.note or "")
            row:Show()
        else
            row.member = nil
            row:Hide()
        end
    end
    feedback:SetHeight(32 + shown * ROW_H + 44)
    feedback:Show()
end

---------------------------------------------------------------------------
-- UI: list of all notes (searchable, click a row to edit)
---------------------------------------------------------------------------
local LIST_ROWS = 15
local LIST_ROW_H = 24
local LIST_W, LIST_H = 860, 520
local FILTERS = { "All", "Good", "Bad", "Guild database" }
-- id, header, width, justify, default sort direction (true = high to low / newest first)
local COLS = {
    { "rating",  "",             18,  "CENTER", true },
    { "name",    "Name",         170, "LEFT",   false },
    { "level",   "Lvl",          32,  "CENTER", true },
    { "guild",   "Guild",        150, "LEFT",   false },
    { "note",    "Note",         215, "LEFT",   false },
    { "dungeon", "Last dungeon", 115, "LEFT",   false },
    { "seen",    "Last seen",    70,  "LEFT",   true },
}
local COL_GAP = 6

local function PassesFilter(e, filter)
    if filter == "Good" then return e.rating == 1 end
    if filter == "Bad" then return e.rating == -1 end
    return true
end

local function SeenShort(t)
    if not t or t == 0 then return "" end
    local days = math.floor((time() - t) / 86400)
    if days <= 0 then return "Today" end
    if days == 1 then return "Yesterday" end
    if days < 7 then return days .. "d ago" end
    return date("%d %b", t)
end

local function SortValue(d, id)
    local e = d.e
    if id == "rating" then return e.rating or 0 end
    if id == "name" then return strlower(e.name or d.key) end
    if id == "level" then return e.level or 0 end
    if id == "guild" then return strlower(e.guild or "~") end -- no guild sorts last
    if id == "note" then return strlower((e.note and e.note ~= "") and e.note or "~") end
    if id == "dungeon" then return strlower(e.runs and e.runs[1] and e.runs[1].d or "~") end
    return d.t -- seen
end

local function SetClassIcon(tex, classFile)
    local coords = classFile and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[classFile]
    if coords then
        tex:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
        tex:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
        tex:Show()
    else
        tex:Hide()
    end
end

local function CreateList()
    local f = MakeWindow("PlayerNotesList", LIST_W, LIST_H, "PlayerNotes")
    f.filter = 1
    f.sortId, f.sortDesc = "seen", true

    -- filter tabs: All / Good / Bad / Guild database (with counts)
    f.tabs = {}
    local prevTab
    for i, name in ipairs(FILTERS) do
        local tab = MakeButton(f, name, 80)
        tab:SetHeight(24)
        if prevTab then tab:SetPoint("LEFT", prevTab, "RIGHT", 4, 0) else tab:SetPoint("TOPLEFT", 14, -32) end
        tab:SetScript("OnClick", function()
            f.filter = i
            FauxScrollFrame_SetOffset(f.scroll, 0)
            f.scroll:SetVerticalScroll(0)
            f:Refresh()
        end)
        if name == "Good" then tab.prefix = Icon(1, 14) .. " " end
        if name == "Bad" then tab.prefix = Icon(-1, 14) .. " " end
        f.tabs[i] = tab
        prevTab = tab
    end

    function f:UpdateTabs(counts)
        for i, tab in ipairs(self.tabs) do
            local name = FILTERS[i]
            tab:SetText((tab.prefix or "") .. name .. "  |cffaaaaaa" .. (counts[name] or 0) .. "|r")
            local fs = tab:GetFontString()
            tab:SetWidth(math.max(70, (fs and fs:GetStringWidth() or 60) + 26))
            if i == self.filter then
                tab:LockHighlight()
                if fs then fs:SetTextColor(1, 0.82, 0) end
            else
                tab:UnlockHighlight()
                if fs then fs:SetTextColor(1, 1, 1) end
            end
        end
    end

    f.search = MakeEditBox(f, 210)
    f.search:SetPoint("TOPRIGHT", -24, -34)
    f.search:SetScript("OnEnterPressed", f.search.ClearFocus)
    f.search:SetScript("OnTextChanged", function() f:Refresh() end)
    f.searchIcon = f.search:CreateTexture(nil, "OVERLAY")
    f.searchIcon:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
    f.searchIcon:SetSize(14, 14)
    f.searchIcon:SetPoint("RIGHT", -2, -1)
    f.searchHint = f.search:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    f.searchHint:SetPoint("LEFT", 4, 0)
    f.searchHint:SetText("Search name, guild, note, dungeon")

    -- column headers: click to sort, click again to reverse
    f.headers = {}
    local x = 20
    for _, col in ipairs(COLS) do
        local id, label, width, justify, defaultDesc = col[1], col[2], col[3], col[4], col[5]
        local h = CreateFrame("Button", nil, f)
        h:SetSize(width + (id == "name" and 20 or 0), 18)
        h:SetPoint("TOPLEFT", x, -66)
        h.text = h:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        h.text:SetAllPoints()
        h.text:SetJustifyH(justify)
        h:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        h.label = (id == "rating") and Icon(1, 12) or label
        h:SetScript("OnClick", function()
            if f.sortId == id then f.sortDesc = not f.sortDesc else f.sortId, f.sortDesc = id, defaultDesc end
            f:Refresh()
        end)
        h:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText("Sort by " .. (label ~= "" and strlower(label) or "rating"))
            GameTooltip:Show()
        end)
        h:SetScript("OnLeave", GameTooltip_Hide)
        h.id = id
        f.headers[#f.headers + 1] = h
        x = x + width + (id == "name" and 20 or 0) + COL_GAP
    end
    f.headerLine = f:CreateTexture(nil, "ARTWORK")
    f.headerLine:SetColorTexture(1, 0.82, 0, 0.25)
    f.headerLine:SetHeight(1)
    f.headerLine:SetPoint("TOPLEFT", 16, -86)
    f.headerLine:SetPoint("TOPRIGHT", -36, -86)

    f.scroll = CreateFrame("ScrollFrame", "PlayerNotesListScroll", f, "FauxScrollFrameTemplate")
    f.scroll:SetPoint("TOPLEFT", 12, -90)
    f.scroll:SetPoint("BOTTOMRIGHT", -34, 48)
    f.scroll:SetScript("OnVerticalScroll", function(self, offset)
        FauxScrollFrame_OnVerticalScroll(self, offset, LIST_ROW_H, function() f:Refresh() end)
    end)

    f.empty = f:CreateFontString(nil, "OVERLAY", "GameFontDisableLarge")
    f.empty:SetPoint("CENTER", 0, 10)
    f.empty:SetWidth(LIST_W - 120)

    f.rows = {}
    local rowW = LIST_W - 56
    for i = 1, LIST_ROWS do
        local row = CreateFrame("Button", nil, f)
        row:SetSize(rowW, LIST_ROW_H)
        row:SetPoint("TOPLEFT", 16, -90 - (i - 1) * LIST_ROW_H)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        if i % 2 == 0 then
            row.stripe = row:CreateTexture(nil, "BACKGROUND")
            row.stripe:SetAllPoints()
            row.stripe:SetColorTexture(1, 1, 1, 0.04)
        end

        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(16, 16)
        row.icon:SetPoint("LEFT", 5, 0)

        row.cells = {}
        local cx = 4 + COLS[1][3] + COL_GAP
        row.classIcon = row:CreateTexture(nil, "ARTWORK")
        row.classIcon:SetSize(16, 16)
        row.classIcon:SetPoint("LEFT", cx, 0)
        for c = 2, #COLS do
            local id, width, justify = COLS[c][1], COLS[c][3], COLS[c][4]
            local font = (id == "name") and "GameFontHighlight"
                or ((id == "dungeon" or id == "seen") and "GameFontDisableSmall" or "GameFontHighlightSmall")
            local fs = row:CreateFontString(nil, "OVERLAY", font)
            local left = cx + (id == "name" and 20 or 0)
            fs:SetPoint("LEFT", left, 0)
            fs:SetWidth(width)
            fs:SetJustifyH(justify)
            fs:SetWordWrap(false)
            row.cells[id] = fs
            cx = cx + width + (id == "name" and 20 or 0) + COL_GAP
        end

        row:SetScript("OnClick", function(self)
            if self.key then OpenEditor(self.key, self.display) end
        end)
        row:SetScript("OnEnter", function(self)
            local e = self.entry
            if not e then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(ColorName(self.display, e.classFile))
            local info = InfoText(e)
            if info ~= "" then GameTooltip:AddLine(info, 1, 1, 1) end
            if e.rating then GameTooltip:AddLine(EntryText(e), 1, 1, 1, true) end
            local seen = SeenText(e)
            if seen ~= "" then GameTooltip:AddLine(seen, 0.6, 0.6, 0.6, true) end
            if e.runs and #e.runs > 0 then
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine("Dungeons together (" .. #e.runs .. "):", 1, 0.82, 0)
                for n = 1, math.min(#e.runs, 8) do
                    GameTooltip:AddLine("  " .. RunLine(e.runs[n]), 1, 1, 1)
                end
                if #e.runs > 8 then GameTooltip:AddLine("  ...and " .. (#e.runs - 8) .. " more", 0.6, 0.6, 0.6) end
            end
            local gsum = GuildSummaryText(self.key)
            if gsum ~= "" then
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine(gsum, 1, 1, 1)
                for _, line in ipairs(GuildLines(self.key, 8)) do GameTooltip:AddLine(line, 1, 1, 1, true) end
            end
            GameTooltip:AddLine("Click to rate or edit", 0.4, 0.8, 1)
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", GameTooltip_Hide)
        f.rows[i] = row
    end

    f.rate = MakeButton(f, "Rate my group", 130)
    f.rate:SetPoint("BOTTOMLEFT", 14, 14)
    f.rate:SetScript("OnClick", function() SlashCmdList.PLAYERNOTES("feedback") end)

    f.add = MakeButton(f, "Note on target", 130)
    f.add:SetPoint("BOTTOMRIGHT", -14, 14)
    f.add:SetScript("OnClick", function()
        local key, display = UnitKey("target")
        if key and not UnitIsUnit("target", "player") then
            OpenEditor(key, display, "target")
        else
            Print("Target a player first, or right-click their name.")
        end
    end)

    f.count = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.count:SetPoint("BOTTOM", 0, 20)

    function f:Refresh()
        if social.dirty then RebuildSocial() end
        local q = strlower(strtrim(self.search:GetText() or ""))
        self.searchHint:SetShown(q == "" and not self.search:HasFocus())
        local filter = FILTERS[self.filter]
        local data = {}

        -- counts for the tab labels
        local counts = { All = 0, Good = 0, Bad = 0, ["Guild database"] = 0 }
        local inDb = {}
        for k, e in pairs(PlayerNotesDB.players) do
            counts.All = counts.All + 1
            if e.rating == 1 then counts.Good = counts.Good + 1
            elseif e.rating == -1 then counts.Bad = counts.Bad + 1 end
            if e.rating then inDb[k] = true end
        end
        if PlayerNotesDB.settings.share then
            for k in pairs(PlayerNotesDB.guild) do
                if GuildRatings(k) then inDb[k] = true end
            end
        end
        for _ in pairs(inDb) do counts["Guild database"] = counts["Guild database"] + 1 end
        self:UpdateTabs(counts)

        local function matches(k, v, glist)
            if q == "" then return true end
            local hay = strlower(k .. " " .. (v.note or "") .. " " .. (v.guild or "") .. " " .. (v.className or "") .. " " .. (v.race or ""))
            if v.runs then for _, r in ipairs(v.runs) do hay = hay .. " " .. strlower(r.d) end end
            for _, rec in ipairs(glist or {}) do hay = hay .. " " .. strlower((rec.n or "") .. " " .. (rec.who or "")) end
            return hay:find(q, 1, true) ~= nil
        end

        if filter == "Guild database" then
            -- the combined guild database: everyone rated by you or a guildmate
            for k in pairs(inDb) do
                local own = PlayerNotesDB.players[k]
                local glist = GuildRatings(k)
                local v = GuildView(k)
                if v and matches(k, v, glist) then
                    local t = math.max(v.lastSeen or 0, (own and own.updated) or 0, glist and glist[1].t or 0)
                    data[#data + 1] = { key = k, e = v, t = t, guildOnly = glist ~= nil and not (own and own.rating) }
                end
            end
        else
            for k, e in pairs(PlayerNotesDB.players) do
                if PassesFilter(e, filter) then
                    local v = GuildView(k) or e
                    if matches(k, v, GuildRatings(k)) then
                        data[#data + 1] = { key = k, e = v, t = math.max(e.lastSeen or 0, e.updated or 0) }
                    end
                end
            end
        end

        local id, desc = self.sortId, self.sortDesc
        table.sort(data, function(a, b)
            local va, vb = SortValue(a, id), SortValue(b, id)
            if va == vb then return a.t > b.t end
            if desc then return va > vb end
            return va < vb
        end)
        for _, h in ipairs(self.headers) do
            local arrow = (h.id == id) and (desc and " |TInterface\\Buttons\\Arrow-Down-Up:10|t" or " |TInterface\\Buttons\\Arrow-Up-Up:10|t") or ""
            h.text:SetText(h.label .. arrow)
        end

        local shown = #data
        self.count:SetText(shown == 1 and "1 player" or (shown .. " players"))
        if shown == 0 then
            if q ~= "" then
                self.empty:SetText("No players match \"" .. q .. "\".")
            elseif filter == "Guild database" then
                self.empty:SetText("Nothing from your guild yet.\nRatings appear here as guildmates using PlayerNotes come online.")
            else
                self.empty:SetText("No ratings yet.\nRight-click a player and choose \"Add player note\",\nor rate your group after a dungeon.")
            end
            self.empty:Show()
        else
            self.empty:Hide()
        end

        FauxScrollFrame_Update(self.scroll, shown, LIST_ROWS, LIST_ROW_H)
        local offset = FauxScrollFrame_GetOffset(self.scroll)
        for i, row in ipairs(self.rows) do
            local d = data[i + offset]
            if d then
                local e = d.e
                row.key, row.entry, row.display = d.key, e, e.name or d.key
                if e.rating and RATINGS[e.rating] then
                    row.icon:SetTexture(RATINGS[e.rating].icon)
                    row.icon:Show()
                else
                    row.icon:Hide()
                end
                SetClassIcon(row.classIcon, e.classFile)
                row.cells.name:SetText(ColorName(row.display, e.classFile))
                row.cells.level:SetText(e.level or "")
                row.cells.guild:SetText(e.guild and ("|cffd0d0d0" .. e.guild .. "|r") or "|cff666666no guild|r")
                local gsum = GuildSummaryText(d.key)
                if d.guildOnly or ((e.note or "") == "" and gsum ~= "") then
                    row.cells.note:SetText(gsum)
                else
                    row.cells.note:SetText(e.note or "")
                end
                row.cells.dungeon:SetText(e.runs and e.runs[1] and e.runs[1].d or "")
                row.cells.seen:SetText(SeenShort(d.t))
                row:Show()
            else
                row.key, row.entry, row.display = nil, nil, nil
                row:Hide()
            end
        end
    end

    f.search:SetScript("OnEditFocusGained", function() f.searchHint:Hide() end)
    f.search:SetScript("OnEditFocusLost", function() f:Refresh() end)
    f:SetScript("OnShow", function() f:Refresh() end)
    return f
end

local function ToggleList()
    list = list or CreateList()
    list:SetShown(not list:IsShown())
end

---------------------------------------------------------------------------
-- Minimap button (drag it around the minimap edge)
---------------------------------------------------------------------------
local minimapButton

local function PlaceMinimapButton()
    local angle = math.rad(PlayerNotesDB.settings.minimapAngle or 200)
    local radius = (Minimap:GetWidth() / 2) + 6
    minimapButton:ClearAllPoints()
    minimapButton:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function SetupMinimapButton()
    if not Minimap then return end
    local b = CreateFrame("Button", "PlayerNotesMinimapButton", Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetSize(20, 20)
    bg:SetPoint("TOPLEFT", 7, -5)

    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(ADDON_ICON)
    icon:SetSize(18, 18)
    icon:SetPoint("TOPLEFT", 7, -6)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")

    b:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            SlashCmdList.PLAYERNOTES("feedback")
        else
            ToggleList()
        end
    end)
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            cx, cy = cx / scale, cy / scale
            PlayerNotesDB.settings.minimapAngle = math.deg(math.atan2(cy - my, cx - mx))
            PlaceMinimapButton()
        end)
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("PlayerNotes")
        GameTooltip:AddLine("Left-click: your notes", 1, 1, 1)
        GameTooltip:AddLine("Right-click: rate your group", 1, 1, 1)
        GameTooltip:AddLine("Drag: move this button", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)

    minimapButton = b
    PlaceMinimapButton()
    b:SetShown(not PlayerNotesDB.settings.hideMinimap)
end

-- Entry in the minimap's addon drop-down, if the client has one.
function PlayerNotes_OnCompartmentClick(_, button)
    if button == "RightButton" then
        SlashCmdList.PLAYERNOTES("feedback")
    else
        ToggleList()
    end
end

---------------------------------------------------------------------------
-- Reminders when grouping with a known player
---------------------------------------------------------------------------
local reminded = {}
local checkPending = false

local function CheckGroup()
    checkPending = false
    if not IsInGroup() then
        wipe(reminded)
        return
    end
    local negative = false
    local track = PlayerNotesDB.settings.trackAll
    local skipFriends = PlayerNotesDB.settings.skipFriends
    for _, m in ipairs(GetGroupMembers()) do
        local e = GetEntry(m.key)
        local first = not reminded[m.key]
        reminded[m.key] = true
        -- no reminder (chat, on-screen or sound) for friends and guildmates
        if e and e.rating and first and not (skipFriends and m.friend) then
            local msg = Icon(e.rating, 16) .. " " .. ColorName(m.display, m.class) .. " — "
                .. ((e.note and e.note ~= "") and e.note or RATINGS[e.rating].label)
            local lastR = e.runs and e.runs[1]
            local gsum = GuildSummaryText(m.key)
            Print("You've grouped with this player before: " .. msg
                .. (lastR and (" |cff888888(last run: " .. lastR.d .. ", " .. date("%d %b", lastR.t) .. ")|r") or "")
                .. (gsum ~= "" and ("  " .. gsum) or ""))
            if PlayerNotesDB.settings.raidWarning and RaidNotice_AddMessage and RaidWarningFrame then
                RaidNotice_AddMessage(RaidWarningFrame, msg, ChatTypeInfo["RAID_WARNING"])
            end
            if e.rating == -1 then negative = true end
        elseif first and not (e and e.rating) and not (skipFriends and m.friend) then
            -- you haven't rated them, but your guild has (shared ratings)
            local glist, counts = GuildRatings(m.key)
            if glist then
                local latest = glist[1]
                Print(ColorName(m.display, m.class) .. " — " .. GuildSummaryText(m.key)
                    .. " |cff888888(latest: " .. (latest.who or "?") .. " " .. Icon(latest.r, 12)
                    .. ((latest.n and latest.n ~= "") and (" " .. latest.n) or "") .. ")|r")
                if counts[-1] > 0 and PlayerNotesDB.settings.raidWarning and RaidNotice_AddMessage and RaidWarningFrame then
                    RaidNotice_AddMessage(RaidWarningFrame, ColorName(m.display, m.class) .. " — " .. GuildSummaryText(m.key), ChatTypeInfo["RAID_WARNING"])
                end
            end
        end
        -- first time in this group counts as one "grouped with"; later updates just refresh info
        if not m.guildmate then -- guildmates aren't recorded
            RecordUnit(m.unit, first, first and track)
        end
    end
    RefreshList()
    if negative and SOUNDKIT then
        PlaySound(SOUNDKIT.RAID_WARNING)
    end
end

local function ScheduleCheck()
    if checkPending then return end
    checkPending = true
    C_Timer.After(1.5, CheckGroup) -- roster names often show "Unknown" for a moment
end

---------------------------------------------------------------------------
-- Dungeon completion -> feedback prompt
---------------------------------------------------------------------------
-- WoW Forever has no Mythic+ and no "dungeon complete" screen, so a run counts as
-- finished when you leave the dungeon (alive) or the group breaks up while you're
-- inside — as long as a boss died or you spent 10+ minutes in there.
local lastMembers, lastRun
local pendingFeedback = false
local run = { inside = false, instanceID = nil, name = nil, enteredAt = 0, bossKilled = false, bosses = 0, members = {}, order = {} }

local function ResetRun(instanceID, name)
    run.instanceID = instanceID
    run.name = name
    run.enteredAt = GetTime()
    run.bossKilled = false
    run.bosses = 0
    run.members, run.order = {}, {}
end

local lastKillAt = 0
local function CountBossKill()
    if not run.inside then return end
    if GetTime() - lastKillAt < 5 then return end
    lastKillAt = GetTime()
    run.bossKilled = true
    run.bosses = run.bosses + 1
end

local function FinishRun(members)
    lastMembers = members
    lastRun = { d = run.name or GetRealZoneText() or "Unknown dungeon", t = time(), bosses = run.bosses }
    for _, m in ipairs(members) do AddRun(m.key, lastRun) end
    RefreshList()
end

local function SnapshotMembers()
    for _, m in ipairs(GetGroupMembers()) do
        if not run.members[m.key] then
            run.members[m.key] = m
            run.order[#run.order + 1] = m
        end
    end
end

local function PromptFeedback()
    if InCombatLockdown() then
        pendingFeedback = true
        return
    end
    pendingFeedback = false
    if feedback and feedback:IsShown() then return end
    ShowFeedback(lastMembers, lastRun)
end

local function MaybePromptRun()
    if #run.order == 0 then return end
    if not run.bossKilled and GetTime() - run.enteredAt < 600 then return end
    FinishRun(run.order)
    ResetRun(nil)
    if PlayerNotesDB.settings.autoFeedback then
        C_Timer.After(2, PromptFeedback)
    end
end

local function UpdateInstanceState()
    local _, instanceType = IsInInstance()
    if instanceType == "party" then
        local name, _, _, _, _, _, _, instanceID = GetInstanceInfo()
        if run.instanceID ~= instanceID then ResetRun(instanceID, SafeVal(name)) end
        run.inside = true
        if IsInGroup() then SnapshotMembers() end
    elseif run.inside then
        run.inside = false
        -- Released spirit after dying = you're a ghost outside, not finished.
        if not UnitIsDeadOrGhost("player") then MaybePromptRun() end
    end
    if not IsInInstance() then StartSync(false) end -- catch up on shared ratings (max every 30 min)
end

local function OnRosterChanged()
    if run.inside then
        if IsInGroup() then
            SnapshotMembers()
        else
            MaybePromptRun() -- group disbanded while you're still inside
        end
    end
end

local function OnLFGComplete()
    if not run.name then run.name = SafeVal((GetInstanceInfo())) end
    FinishRun(GetGroupMembers())
    ResetRun(run.inside and run.instanceID or nil, run.inside and run.name or nil)
    if PlayerNotesDB.settings.autoFeedback and #lastMembers > 0 then
        C_Timer.After(4, PromptFeedback)
    end
end

---------------------------------------------------------------------------
-- Tooltip line on players you've rated
---------------------------------------------------------------------------
local function AddTooltipLine(tooltip)
    if tooltip ~= GameTooltip then return end
    local _, unit = tooltip:GetUnit()
    local key = UnitKey(unit)
    if not key then return end
    local e = GetEntry(key)
    local gsum = GuildSummaryText(key)
    if not e and gsum == "" then return end
    if e then RecordUnit(unit, false, false) end -- keep level/guild fresh
    if PlayerNotesDB.settings.skipFriends and IsFriendOrGuildmate(unit) then return end
    if e and e.rating then
        tooltip:AddLine(EntryText(e), 1, 1, 1, true)
    end
    if gsum ~= "" then
        tooltip:AddLine(gsum, 1, 1, 1)
        for _, line in ipairs(GuildLines(key, 3)) do tooltip:AddLine(line, 1, 1, 1, true) end
    end
    if not e then return end
    local seen = SeenText(e)
    if seen ~= "" then
        tooltip:AddLine("|cff33ccffPlayerNotes|r |cff888888" .. seen .. "|r", 1, 1, 1, true)
    end
    local lastRunText = LastRunText(e)
    if lastRunText ~= "" then
        tooltip:AddLine(lastRunText, 1, 1, 1, true)
    end
end

local function SetupTooltip()
    local safe = function(tt) pcall(AddTooltipLine, tt) end
    if TooltipDataProcessor and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, safe)
    else
        GameTooltip:HookScript("OnTooltipSetUnit", safe)
    end
end

---------------------------------------------------------------------------
-- Right-click menu entry on players (party frames, target, chat names...)
---------------------------------------------------------------------------
local function SetupMenus()
    if not (Menu and Menu.ModifyMenu) then return end
    local function AddMenu(_, root, ctx)
        if not ctx then return end
        local key, display, unit
        if ctx.unit then key, display = UnitKey(ctx.unit); unit = key and ctx.unit end
        if not key and ctx.name then key, display = KeyFromText(ctx.name, ctx.server) end
        if not key then return end
        if key == (UnitKey("player")) then return end
        if social.dirty then RebuildSocial() end
        if social.keys[key] == "guild" then return end -- guildmates aren't kept in PlayerNotes
        root:CreateDivider()
        root:CreateTitle("PlayerNotes")
        root:CreateButton(GetEntry(key) and "Edit player note" or "Add player note", function()
            OpenEditor(key, display, unit)
        end)
    end
    for _, tag in ipairs({ "MENU_UNIT_PLAYER", "MENU_UNIT_PARTY", "MENU_UNIT_RAID_PLAYER",
                           "MENU_UNIT_TARGET", "MENU_UNIT_FOCUS", "MENU_UNIT_FRIEND",
                           "MENU_UNIT_ENEMY_PLAYER" }) do
        pcall(Menu.ModifyMenu, tag, AddMenu)
    end
end

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
local function Help()
    Print("commands:")
    print("  /pn  — note for your target (or open your notes list)")
    print("  /pn add Name-Realm  — add or edit a note")
    print("  /pn feedback  — rate your current (or last dungeon) group")
    print("  /pn list  — open your notes list")
    print("  /pn print  — print all notes to chat")
    print("  /pn minimap  — show/hide the minimap button")
    print("  /pn delete Name-Realm  — remove a note")
    print("  /pn share  — turn the shared guild database on or off (on by default)")
    print("  /pn sharenotes  — whether new ratings share their note by default (yes by default)")
    print("  /pn sync  — catch up with online guildmates now")
    print("  /pn check  — check whether your target counts as a friend or guildmate")
    print("  /pn friends  — show/hide friends and guildmates (rating window, tooltips, reminders)")
    print("  /pn track  — toggle recording everyone you group with (not just rated players)")
    print("  /pn auto  — toggle the automatic post-dungeon prompt")
    print("  /pn warn  — toggle the big on-screen reminder")
end

SLASH_PLAYERNOTES1 = "/playernotes"
SLASH_PLAYERNOTES2 = "/pn"
SlashCmdList.PLAYERNOTES = function(msg)
    local cmd, rest = strtrim(msg or ""):match("^(%S*)%s*(.-)$")
    cmd = strlower(cmd or "")

    if cmd == "" or cmd == "target" then
        local key, display = UnitKey("target")
        if key and not UnitIsUnit("target", "player") then
            OpenEditor(key, display, "target")
        else
            ToggleList()
        end
    elseif cmd == "help" then
        Help()
    elseif cmd == "add" or cmd == "edit" then
        local key, display
        local unit
        if rest ~= "" then key, display = KeyFromText(rest) else key, display = UnitKey("target"); unit = "target" end
        if key then OpenEditor(key, display, unit) else Print("Usage: /pn add Name-Realm (or target someone)") end
    elseif cmd == "feedback" or cmd == "fb" then
        if IsInGroup() then
            local inside = run.inside and run.name
            ShowFeedback(GetGroupMembers(), inside and { d = run.name, t = time(), bosses = run.bosses } or nil, true)
        else
            ShowFeedback(lastMembers, lastRun, true)
        end
    elseif cmd == "list" then
        ToggleList()
    elseif cmd == "print" then
        local keys = {}
        for k in pairs(PlayerNotesDB.players) do keys[#keys + 1] = k end
        table.sort(keys)
        if #keys == 0 then Print("No notes yet.") return end
        Print(#keys .. " player(s):")
        for _, k in ipairs(keys) do
            local e = PlayerNotesDB.players[k]
            local info = InfoText(e)
            print("  " .. (e.name or k) .. (info ~= "" and ("  |cffaaaaaa" .. info .. "|r") or "") .. "  " .. EntryText(e))
        end
    elseif cmd == "delete" or cmd == "del" or cmd == "remove" then
        local key = KeyFromText(rest)
        if key and GetEntry(key) then
            local had = GetEntry(key)
            DeleteEntry(key)
            if had.rating then ShareDelete(key, had.name) end
            Print("Deleted note for " .. rest)
        else
            Print("No note found for " .. (rest ~= "" and rest or "?"))
        end
    elseif cmd == "minimap" then
        PlayerNotesDB.settings.hideMinimap = not PlayerNotesDB.settings.hideMinimap
        if minimapButton then minimapButton:SetShown(not PlayerNotesDB.settings.hideMinimap) end
        Print("Minimap button " .. (PlayerNotesDB.settings.hideMinimap and "hidden" or "shown"))
    elseif cmd == "share" then
        PlayerNotesDB.settings.share = not PlayerNotesDB.settings.share
        if PlayerNotesDB.settings.share then
            if not IsInGuild() then
                Print("Guild sharing ON, but you're not in a guild. It starts when you join one.")
            else
                Print("Guild sharing ON. Your ratings, shared notes and player details join your guild's PlayerNotes database.")
                StartSync(true)
            end
        else
            Print("Guild sharing OFF. Nothing is sent or received, and guild ratings are hidden.")
        end
        RefreshList()
    elseif cmd == "sharenotes" then
        PlayerNotesDB.settings.shareNotesDefault = not PlayerNotesDB.settings.shareNotesDefault
        Print("New ratings share their note by default: " .. (PlayerNotesDB.settings.shareNotesDefault and "YES" or "NO")
            .. ". You can still tick or untick it per rating.")
    elseif cmd == "sync" then
        if not ShareOn() then
            Print("Guild sharing is off. Type /pn share to turn it on.")
        else
            StartSync(true)
            Print("Syncing with online guildmates" .. (IsInInstance() and " once you leave this instance." or "..."))
        end
    elseif cmd == "check" then
        RequestSocialData()
        RebuildSocial()
        local n = 0
        for _ in pairs(social.keys) do n = n + 1 end
        Print("Known guildmates and friends: " .. n .. (social.guild and (" (your guild: " .. social.guild .. ")") or " (not in a guild)"))
        if UnitExists("target") and UnitIsPlayer("target") then
            local _, display = UnitKey("target")
            local reason = SocialReason("target")
            local why = { guild = "guildmate", friend = "friend", bnet = "Battle.net friend" }
            Print((display or "Target") .. ": " .. (reason and ("|cff40ff40" .. why[reason] .. " - hidden|r") or "|cffffd100not a friend or guildmate|r"))
        end
    elseif cmd == "friends" then
        PlayerNotesDB.settings.skipFriends = not PlayerNotesDB.settings.skipFriends
        Print("Friends and guildmates (rating window, tooltips, reminders): " .. (PlayerNotesDB.settings.skipFriends and "HIDDEN" or "SHOWN"))
    elseif cmd == "track" then
        PlayerNotesDB.settings.trackAll = not PlayerNotesDB.settings.trackAll
        Print("Recording everyone you group with " .. (PlayerNotesDB.settings.trackAll and "ON" or "OFF (only players you rate)"))
    elseif cmd == "auto" then
        PlayerNotesDB.settings.autoFeedback = not PlayerNotesDB.settings.autoFeedback
        Print("Post-dungeon prompt " .. (PlayerNotesDB.settings.autoFeedback and "ON" or "OFF"))
    elseif cmd == "warn" then
        PlayerNotesDB.settings.raidWarning = not PlayerNotesDB.settings.raidWarning
        Print("On-screen reminder " .. (PlayerNotesDB.settings.raidWarning and "ON" or "OFF"))
    else
        Help()
    end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:SetScript("OnEvent", function(self, event, ...)
    local arg1 = ...
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON then return end
        PlayerNotesDB = PlayerNotesDB or {}
        PlayerNotesDB.players = PlayerNotesDB.players or {}
        PlayerNotesDB.settings = PlayerNotesDB.settings or {}
        local s = PlayerNotesDB.settings
        if s.autoFeedback == nil then s.autoFeedback = true end
        if s.raidWarning == nil then s.raidWarning = true end
        if s.trackAll == nil then s.trackAll = false end
        if s.skipFriends == nil then s.skipFriends = true end
        if s.share == nil then s.share = true end
        if s.shareNotesDefault == nil then s.shareNotesDefault = true end
        PlayerNotesDB.guild = PlayerNotesDB.guild or {}
        PlayerNotesDB.guildNewest = PlayerNotesDB.guildNewest or {}
        PlayerNotesDB.deleted = PlayerNotesDB.deleted or {}
        PlayerNotesDB.guildDeleted = PlayerNotesDB.guildDeleted or {}
        if not s.neutralRemoved then
            -- ratings are good or bad now: old neutral ratings become "not rated" (notes kept)
            for _, e in pairs(PlayerNotesDB.players) do
                if e.rating == 0 then e.rating = nil end
            end
            for k, g in pairs(PlayerNotesDB.guild) do
                for rater, rec in pairs(g.by) do
                    if rec.r == 0 then g.by[rater] = nil end
                end
            end
            s.neutralRemoved = true
        end
        if not s.unratedRemoved then
            -- PlayerNotes keeps only players you've rated
            local n = 0
            for k, e in pairs(PlayerNotesDB.players) do
                if not e.rating then PlayerNotesDB.players[k] = nil; n = n + 1 end
            end
            s.trackAll = false
            s.unratedRemoved = true
            if n > 0 then C_Timer.After(9, function() Print("Removed " .. n .. " unrated player(s). PlayerNotes now only keeps players you've rated.") end) end
        end
        if not s.shareMigrated then
            -- notes written before guild sharing existed stay private
            for _, e in pairs(PlayerNotesDB.players) do
                if e.note and e.note ~= "" and e.shareNote == nil then e.shareNote = false end
            end
            s.shareMigrated = true
            C_Timer.After(8, function()
                Print("New: your ratings are now shared with guildmates who use PlayerNotes, and theirs with you. Notes you wrote before stay private. Type /pn share to turn sharing off.")
            end)
        end
        if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
            C_ChatInfo.RegisterAddonMessagePrefix(COMM_PREFIX)
        end
        pcall(self.RegisterEvent, self, "CHAT_MSG_ADDON")
        C_Timer.After(20, function() StartSync(true) end) -- give the guild roster time to load
        C_Timer.After(10, function() RebuildSocial() end) -- removes guildmates once the roster is in

        SetupTooltip()
        SetupMenus()
        SetupMinimapButton()

        self:RegisterEvent("GROUP_ROSTER_UPDATE")
        self:RegisterEvent("PLAYER_ENTERING_WORLD")
        self:RegisterEvent("ZONE_CHANGED_NEW_AREA")
        self:RegisterEvent("ENCOUNTER_END")
        self:RegisterEvent("BOSS_KILL")
        pcall(self.RegisterEvent, self, "LFG_COMPLETION_REWARD") -- only if Forever has a Dungeon Finder
        self:RegisterEvent("PLAYER_REGEN_ENABLED")
        for _, e in ipairs({ "GUILD_ROSTER_UPDATE", "PLAYER_GUILD_UPDATE", "FRIENDLIST_UPDATE",
                             "BN_FRIEND_LIST_SIZE_CHANGED", "BN_FRIEND_INFO_CHANGED", "BN_CONNECTED" }) do
            pcall(self.RegisterEvent, self, e)
        end
        RequestSocialData()
        self:UnregisterEvent("ADDON_LOADED")
        UpdateInstanceState()
    elseif event == "GUILD_ROSTER_UPDATE" or event == "FRIENDLIST_UPDATE"
        or event == "BN_FRIEND_LIST_SIZE_CHANGED" or event == "BN_FRIEND_INFO_CHANGED" or event == "BN_CONNECTED" then
        social.dirty = true
        -- re-read soon (once per burst of events) so guildmates are removed right after
        -- the roster loads, not only the next time something happens to check it
        if not social.rebuildQueued then
            social.rebuildQueued = true
            C_Timer.After(2, function()
                social.rebuildQueued = false
                if social.dirty then RebuildSocial() end
            end)
        end
    elseif event == "CHAT_MSG_ADDON" then
        local prefix, text, channel, sender = ...
        if prefix == COMM_PREFIX then pcall(OnAddonMessage, prefix, text, channel, sender) end
    elseif event == "PLAYER_GUILD_UPDATE" then
        RequestSocialData()
    elseif event == "GROUP_ROSTER_UPDATE" then
        ScheduleCheck()
        OnRosterChanged()
    elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        ScheduleCheck()
        UpdateInstanceState()
    elseif event == "ENCOUNTER_END" then
        local success = select(5, ...)
        if not IsSecret(success) and success == 1 then CountBossKill() end
    elseif event == "BOSS_KILL" then
        CountBossKill() -- both events can fire for one kill; CountBossKill ignores the repeat
    elseif event == "LFG_COMPLETION_REWARD" then
        OnLFGComplete()
    elseif event == "PLAYER_REGEN_ENABLED" then
        if pendingFeedback then PromptFeedback() end
    end
end)
