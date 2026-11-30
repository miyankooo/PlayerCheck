local addonName, ns = ...

-- The addon has no window or settings page: its one surface is its entry on player menus. So the welcome
-- line has no link; it says what the addon does, where to start and where the commands are. The help line
-- opens with the same where-to-start sentence.
local START = "Right-click a player's portrait or chat name and pick Player Check."
local WELCOME = "Shows links to any player's gear, logs and rankings, ready to copy into your browser. " .. START
    .. " Type /pc help for the commands."
local HELP = START .. " Type /pc and a name and surname to check any player, /pc intro to see the welcome line"
    .. " again or /pc help for this list."
local UNKNOWN = "Unknown command. To check a player, type /pc and their name and surname."

-- No saved table yet means the account's first login with the addon. The table holds only the dialog's
-- Close After Copying choice; the addon has no help tip whose flag it would hold.
local firstRun = false

EventUtil.ContinueOnAddOnLoaded(addonName, function()
    firstRun = PlayerCheckDB == nil
    PlayerCheckDB = PlayerCheckDB or {}
end)

-- At login the client's own load lines are already in chat.
EventUtil.ContinueOnPlayerLogin(function()
    if firstRun then
        ns.Print(WELCOME)
    end
end)

-- We capitalize typed name parts because Check PvP matches only the game's spelling to keep its link working.
local function capitalize(part)
    return part:sub(1, 1):upper() .. part:sub(2):lower()
end

-- With nothing to open, the bare command prints the help line. intro replays the welcome line; there is no
-- tip flag to clear.
SLASH_PLAYERCHECK1, SLASH_PLAYERCHECK2 = "/playercheck", "/pc"
SlashCmdList.PLAYERCHECK = function(message)
    local input = strtrim(message or "")
    local command = input:lower()
    if command == "" or command == "help" or command == "?" then
        ns.Print(HELP)
        return
    elseif command == "intro" then
        ns.Print(WELCOME)
        return
    end

    -- We use the player's own ruleset because a typed name carries none to offer every site's link.
    local displayName, links = ns.PlayerLinks((input:gsub("[^%s%-]+", capitalize)), nil, ns.Ruleset())
    if not links then
        ns.Print(UNKNOWN)
        return
    end

    -- We defer the window because the chat box still holds focus to let the first link take it.
    C_Timer.After(0, function()
        ns.ShowCopyDialog(displayName, links)
    end)
end
