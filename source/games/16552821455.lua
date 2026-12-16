return function(ctx)
	local Players = game:GetService("Players")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local VirtualInputManager = game:GetService("VirtualInputManager")
	local RunService = game:GetService("RunService")
	local Workspace = game:GetService("Workspace")
	local plr = Players.LocalPlayer

	local state = {
		autoGens = false,
		autoSkillcheck = false,
		autoTeleport = true,
		skillcheckBound = false,
		genTimeout = 60,
		currentSkillCheckType = nil,
		lastSkillCheckTime = 0,
	}

	local function getRoot()
		local char = plr.Character
		return char and char:FindFirstChild("HumanoidRootPart")
	end

	local function getGenerators()
		local room = Workspace:FindFirstChild("CurrentRoom")
		return room and room:FindFirstChild("Generators")
	end

	local function getPrompt(gen)
		local p = gen:FindFirstChild("Prompt")
		local att = p and p:FindFirstChild("Attachment")
		return att and att:FindFirstChildOfClass("ProximityPrompt")
	end

	local function isFinished(gen)
		local stats = gen:FindFirstChild("Stats")
		if not stats then return false end

		local cur = stats:FindFirstChild("CurrentAmount")
		local req = stats:FindFirstChild("RequiredAmount")

		if cur and req and req.Value > 0 and cur.Value >= req.Value then
			return true
		end

		local done = stats:FindFirstChild("Completed")
		return done and done.Value == true
	end

	local function isBusy(gen)
		local stats = gen:FindFirstChild("Stats")
		if not stats then return false end

		for i = 1, 8 do
			local name = i == 1 and "ActivePlayer" or "ActivePlayer" .. i
			local v = stats:FindFirstChild(name)

			if v and v.Value and v.Value ~= plr.Character then
				return true
			end
		end

		return false
	end

	local function getTp(gen)
		local movement = gen:GetAttribute("MinigameType") == "MovementTreadmill"
		local folder

		if movement then
			folder = gen:FindFirstChild("TreadmillTeleportPositions")
				or gen:FindFirstChild("TeleportPositions")
		else
			folder = gen:FindFirstChild("TeleportPositions")
		end

		if folder then
			for _, v in ipairs(folder:GetChildren()) do
				if v:IsA("BasePart") then
					return v
				end
			end
		end

		return gen:FindFirstChild("Prompt")
	end

	local function teleportTo(gen)
		local root = getRoot()
		local pos = getTp(gen)

		if not root or not pos then return false end

		root.CFrame = pos.CFrame + Vector3.new(0, 3, 0)
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero

		return true
	end

	local function firePrompt(gen)
		local pp = getPrompt(gen)
		if not pp or not pp.Enabled then return false end

		if fireproximityprompt then
			fireproximityprompt(pp)
		else
			pp:InputHoldBegin()
			task.wait(pp.HoldDuration + .05)
			pp:InputHoldEnd()
		end

		return true
	end

	local function processGenerator(gen)
		if isFinished(gen) or isBusy(gen) then return false end

		if state.autoTeleport then
			teleportTo(gen)
			task.wait(.25)
		end

		if isFinished(gen) then return false end
		if not firePrompt(gen) then return false end

		local start = os.clock()

		while state.autoGens and gen.Parent and os.clock() - start < state.genTimeout do
			if isFinished(gen) then
				return true
			end

			local stats = gen:FindFirstChild("Stats")

			if stats then
				local ours = false
				local someone = false

				for i = 1, 8 do
					local name = i == 1 and "ActivePlayer" or "ActivePlayer" .. i
					local v = stats:FindFirstChild(name)

					if v and v.Value then
						someone = true
						if v.Value == plr.Character then
							ours = true
						end
					end
				end

				if someone and not ours then
					return false
				end
			end

			task.wait(.15)
		end

		return false
	end

	local HudPort = require(ReplicatedStorage.SharedUtils.HudPort)
	local skillchecks = HudPort.get("Skillchecks")
	local tapping = false

	local function tap()
		VirtualInputManager:SendMouseButtonEvent(0, 0, 0, true, game, 0)
		VirtualInputManager:SendMouseButtonEvent(0, 0, 0, false, game, 0)
	end

	local function setupSkillcheck()
		if state.skillcheckBound then return end
		state.skillcheckBound = true

		RunService.RenderStepped:Connect(function()
			if not state.autoSkillcheck then
				tapping = false
				return
			end

			local horizontal = skillchecks:get("horizontal")
			local judge = skillchecks:get("horizontalJudge")
			local prompt = skillchecks:get("promptType")

			state.currentSkillCheckType = prompt

			if horizontal and judge then
				local good, great = judge()

				if great and not tapping then
					tapping = true
					state.lastSkillCheckTime = os.clock()
					skillchecks:fire("tap")
				elseif not great then
					tapping = false
				end

				return
			end

			if prompt == "treadmillTap" then
				tap()
			end
		end)
	end

	setupSkillcheck()

	task.spawn(function()
		while true do
			task.wait(.3)

			if not state.autoGens then
				continue
			end

			local gens = getGenerators()
			if not gens then
				continue
			end

			local root = getRoot()
			local closest
			local dist = math.huge

			if root then
				for _, gen in ipairs(gens:GetChildren()) do
					if gen:IsA("Model") and not isFinished(gen) and not isBusy(gen) then
						local pos = getTp(gen)

						if pos then
							local d = (root.Position - pos.Position).Magnitude

							if d < dist then
								dist = d
								closest = gen
							end
						end
					end
				end
			end

			if closest then
				processGenerator(closest)
				task.wait(.3)
			end
		end
	end)

	return {
		features = {
			{type = "section", name = "Auto Gens"},
			{
				type = "toggle",
				name = "Auto Gens",
				default = false,
				callback = function(on)
					state.autoGens = on
					ctx.notify(on and "Auto Gens ON" or "Auto Gens OFF")
				end,
			},
			{
				type = "toggle",
				name = "Auto Teleport",
				default = true,
				callback = function(on)
					state.autoTeleport = on
				end,
			},
			{type = "section", name = "Skillcheck"},
			{
				type = "toggle",
				name = "Auto Skillcheck",
				default = false,
				callback = function(on)
					state.autoSkillcheck = on
					ctx.notify(on and "Auto Skillcheck ON" or "Auto Skillcheck OFF")
				end,
			},
		},
	}
end
