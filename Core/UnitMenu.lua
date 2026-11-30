local _, ns = ...

local ENTRY_HELP = "Shows links to %s's gear, logs and rankings, ready to copy into your browser."
-- The entry's label, the addon's name spelled as two words.
local ENTRY_LABEL = "Player Check"
local NAME_HIDDEN = "Player names are hidden from addons in battlegrounds, dungeons and raids. "
    .. "The links are back once you leave."

-- Every unit menu Forever opens on a player: "MENU_UNIT_" plus the name UnitPopup_OpenMenu receives.
local MENU_TAGS = {
    "MENU_UNIT_SELF",
    "MENU_UNIT_PLAYER",
    "MENU_UNIT_PARTY",
    "MENU_UNIT_RAID_PLAYER",
    "MENU_UNIT_ENEMY_PLAYER",
    "MENU_UNIT_RAID",
    "MENU_UNIT_FOCUS",
    "MENU_UNIT_FRIEND",
    "MENU_UNIT_FRIEND_OFFLINE",
    "MENU_UNIT_CHAT_ROSTER",
    "MENU_UNIT_PVP_SCOREBOARD",
    "MENU_UNIT_COMMUNITIES_GUILD_MEMBER",
    "MENU_UNIT_COMMUNITIES_WOW_MEMBER",
    "MENU_UNIT_RECENT_ALLY",
    "MENU_UNIT_RECENT_ALLY_OFFLINE",
}

-- Unit menus pass the name and surname apart. Chat, rosters and the scoreboard pass one joined name,
-- "First Surname" or the link form "First-Surname". Names hold no spaces or hyphens, so the first two
-- parts are the name and surname, and anything after them is dropped.
local function linksFor(name, surname, ruleset)
    if not name then
        return nil
    end
    local first, second = name:match("^([^%s%-]+)[%s%-]+([^%s%-]+)")
    if first then
        name, surname = first, second
    end
    local links = ns.Links(name, surname, ruleset)
    if links then
        return NameUtil.GetFullNameWithoutRealm(name, surname), links
    end
end

-- An NPC, such as a focused one, has no armory page. Every other menu shows a player from the player's own
-- world, so they share the player's ruleset.
local function readUnitPlayer(context)
    local unit = context.unit
    if unit and UnitExists(unit) and not UnitIsPlayer(unit) then
        return nil
    end
    return linksFor(context.name, context.surname, ns.Ruleset())
end

-- A Battle.net friend's menu carries the account, so the links need the WoW character they play in this
-- region. characterName may hold the joined name; otherwise the surname comes from the character's GUID. The
-- account says nothing of their ruleset, so only the sites that need none are offered.
local function readBNetPlayer(context)
    local info = context.bnetIDAccount and C_BattleNet.GetAccountInfoByID(context.bnetIDAccount)
    local game = info and info.gameAccountInfo
    if not game or game.clientProgram ~= BNET_CLIENT_WOW or not game.isInCurrentRegion then
        return nil
    end
    local surname = game.playerGuid and select(7, GetPlayerInfoByGUID(game.playerGuid))
    return linksFor(game.characterName, surname)
end

-- A Group Finder listing's menu is its leader's. Listings come from the player's own world, so the leader
-- shares the player's ruleset.
local function readListingLeader(context)
    local info = C_LFGList.GetSearchResultInfo(context.resultID)
    return linksFor(info and info.leaderName, nil, ns.Ruleset())
end

-- The listing under the cursor, which a right-click on it has just opened a menu for. Delisted listings and the
-- player's own open none (Blizzard_LFGVanilla_Browse.lua:521-531).
local function listingUnderCursor()
    local browse = LFGBrowseFrame
    if not browse or not browse:IsVisible() then
        return nil
    end
    for _, entry in browse.ScrollBox:EnumerateFrames() do
        if entry.resultID and entry:IsMouseOver() then
            return entry.resultID
        end
    end
end

-- Blizzard's unit menus open with the player's name as their first element (UnitPopupShared.lua:112), so
-- the entry goes right under it.
local FIRST_ENTRY = 2

-- The entry: enabled with the player's links, or greyed when the name is hidden.
local function createEntry(ok, displayName, links)
    -- Inside battlegrounds, dungeons and raids a name is a secret value (for listings SecretInChatMessagingLockdown),
    -- and any string operation on it throws, so the read runs in pcall and a throw means the name is hidden. The
    -- entry then stays, greyed, and says why in a red line, as the dungeon finder greys a dungeon
    -- (LFDFrame.lua:410-415). canaccessvalue cannot guard the read: it rejects secrets from tainted callers.
    if not ok then
        local button = MenuUtil.CreateButton(ENTRY_LABEL)
        button:SetEnabled(false)
        button:SetTooltip(function(tooltip)
            GameTooltip_SetTitle(tooltip, ENTRY_LABEL)
            GameTooltip_AddNormalLine(tooltip, ENTRY_HELP:format("this player"))
            GameTooltip_AddErrorLine(tooltip, NAME_HIDDEN)
        end)
        return button
    end
    if not links then
        return nil
    end
    -- Deferred so the menu closes before the dialog takes keyboard focus.
    local button = MenuUtil.CreateButton(ENTRY_LABEL, function()
        C_Timer.After(0, function()
            ns.ShowCopyDialog(displayName, links)
        end)
    end)
    button:SetTooltip(function(tooltip)
        GameTooltip_SetTitle(tooltip, ENTRY_LABEL)
        GameTooltip_AddNormalLine(tooltip, ENTRY_HELP:format(displayName))
    end)
    return button
end

local function entryFrom(readPlayer)
    return function(_, root, context)
        local button = createEntry(pcall(readPlayer, context))
        if not button then
            return
        end

        -- Insert is the description's own method that CreateButton appends with (Menu.lua:427), here given
        -- the index under the name. Menu.PopulateDescription runs this after Blizzard's generator, so the
        -- name is already in place. The entry carries the addon's name, so it needs no title above it. A
        -- menu that already has a divider under the name, such as a recent ally's (hasMainTitleDivider,
        -- UnitPopupShared.lua:133), gets no second one.
        root:Insert(button, FIRST_ENTRY)
        if not context.hasMainTitleDivider then
            root:Insert(MenuUtil.CreateDivider(), FIRST_ENTRY + 1)
        end
    end
end

local addUnitEntry = entryFrom(readUnitPlayer)
for _, tag in ipairs(MENU_TAGS) do
    Menu.ModifyMenu(tag, addUnitEntry)
end
Menu.ModifyMenu("MENU_UNIT_BN_FRIEND", entryFrom(readBNetPlayer))

-- A Group Finder listing's menu has no tag (Blizzard_LFGVanilla_Browse.lua:1014), so ModifyMenu cannot reach it.
-- Every context menu is filled by Menu.PopulateDescription right before it opens (MenuUtil.lua:159), so a secure
-- hook adds the entry to the one filled for the listing under the cursor. Dropdowns refill their menus through
-- the same call (DropdownButton.lua:252) and are skipped.
local addListingEntry = entryFrom(readListingLeader)
hooksecurefunc(Menu, "PopulateDescription", function(_, ownerRegion, description)
    local resultID = listingUnderCursor()
    if resultID and not IsDropdownButtonIntrinsic(ownerRegion) then
        addListingEntry(ownerRegion, description, { resultID = resultID })
    end
end)
