-- GuildSearchForever: search the guild roster in the Communities frame,
-- honoring the built-in "Show Offline" checkbox and showing a live match count.

-- Pure, testable matcher (no WoW APIs) ------------------------------------
local function searchable(memberInfo)
	return table.concat({
		memberInfo.name or "",
		memberInfo.guildRank or "",
		memberInfo.memberNote or "",
		memberInfo.zone or "",
		memberInfo.level or "",
	}, "\1"):lower()
end

local function matches(memberInfo, query)
	if query == "" then return true end
	-- "X-Y" / "X - Y": filter by numeric level range (swap if reversed).
	local lo, hi = query:match("^(%d+)%s*%-%s*(%d+)$")
	if lo then
		lo, hi = tonumber(lo), tonumber(hi)
		if lo > hi then lo, hi = hi, lo end
		local lvl = tonumber(memberInfo.level)
		return lvl ~= nil and lvl >= lo and lvl <= hi
	end
	return searchable(memberInfo):find(query:lower(), 1, true) ~= nil
end

-- WoW wiring -------------------------------------------------------------
local query = ""

-- The "Show Offline" checkbox lives on its own row above the column headers;
-- find it by debug name so we sit on that row instead of over the columns.
local function findShowOffline(memberList)
	for _, root in ipairs({ memberList, memberList:GetParent() }) do
		for _, c in ipairs({ root:GetChildren() }) do
			if c:IsObjectType("CheckButton") and (c:GetDebugName() or ""):lower():find("offline", 1, true) then
				return c
			end
		end
	end
end

local function HookRoster(memberList)
	local search = CreateFrame("EditBox", nil, memberList, "SearchBoxTemplate")
	search:SetSize(150, 20)
	local offline = findShowOffline(memberList)
	if offline then
		local label = offline  -- anchor past the checkbox's text label, not the box itself
		for _, r in ipairs({ offline:GetRegions() }) do
			if r:IsObjectType("FontString") then label = r; break end
		end
		search:SetPoint("LEFT", label, "RIGHT", 20, 0)  -- just right of "Show Offline", small pad
	else
		search:SetPoint("BOTTOMRIGHT", memberList, "TOPRIGHT", 0, 5)  -- fallback if checkbox not found
	end
	search.Instructions:SetText("Search roster")

	local count = memberList:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	count:SetPoint("LEFT", search, "RIGHT", 8, 0)
	count:SetJustifyH("LEFT")

	-- The native SearchBoxTemplate gives us the clear (X) button and Escape-to-clear.
	search:HookScript("OnTextChanged", function(self)
		query = strtrim(self:GetText() or "")
		memberList:RefreshListDisplay()
	end)

	-- sortedMemberList is already filtered by the Show Offline checkbox, so
	-- filtering it here honors online/offline for free.
	hooksecurefunc(memberList, "RefreshListDisplay", function(self)
		local active = self.expandedDisplay -- the full roster view (checkbox is shown here)
		search:SetShown(active)
		if not active or query == "" or not self.sortedMemberList then
			count:SetText("")
			return
		end

		local shown, dp = 0, CreateDataProvider()
		for _, memberInfo in ipairs(self.sortedMemberList) do
			if matches(memberInfo, query) then
				dp:Insert({ memberInfo = memberInfo })
				shown = shown + 1
			end
		end
		self.ScrollBox:SetDataProvider(dp, ScrollBoxConstants.RetainScrollPosition)

		local guildColumnIndex = self:GetGuildColumnIndex()
		self.ScrollBox:ForEachFrame(function(button)
			button:SetExpanded(active)
			if button.SetGuildColumnIndex then
				button:SetGuildColumnIndex(guildColumnIndex)
			end
		end)

		count:SetText(("|cffffd100%d|r / %d"):format(shown, #self.sortedMemberList))
	end)
end

EventUtil.ContinueOnAddOnLoaded("Blizzard_Communities", function()
	if CommunitiesFrame and CommunitiesFrame.MemberList then
		HookRoster(CommunitiesFrame.MemberList)
	end
end)
