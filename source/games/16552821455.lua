--hi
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
		genTimeout = 60,
		skillcheckBound = false,
	}

	local function getRoot()
		local char = plr.Character
		return char and char:FindFirstChild("HumanoidRootPart")
	end

	local function getGenerators()
		local room = Workspace:FindFirstChild("CurrentRoom")
		return room and room:FindFirstChild("Generators")
	end

	local function getPromptPart(gen)
		return gen:FindFirstChild("Prompt")
	end

	local function getPrompt(gen)
		local obj = getPromptPart(gen)
		local att = obj and obj:FindFirstChild("Attachment")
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

	local function teleportTo(gen)
		local root = getRoot()
		local obj = getPromptPart(gen)
		if not root or not obj then return end

		root.CFrame = obj.CFrame * CFrame.new(0, 0, 3)
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
	end

	local function startGen(gen)
		if isFinished(gen) then return false end

		if state.autoTeleport then
			teleportTo(gen)
			task.wait(.15)
		end

		local pp = getPrompt(gen)
		if not pp or not pp.Enabled then return false end

		fireproximityprompt(pp)
		return true
	end

	local function processGenerator(gen)
		if isFinished(gen) or isBusy(gen) then return end
		if not startGen(gen) then return end

		local started = os.clock()

		while state.autoGens and gen.Parent and os.clock() - started < state.genTimeout do
			if isFinished(gen) then
				return
			end

			task.wait(.2)
		end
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

			if horizontal and judge then
				local good, great = judge()

				if great and not tapping then
					tapping = true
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
			if state.autoGens then
				local gens = getGenerators()
				local root = getRoot()

				if gens and root then
					local closest
					local dist = math.huge

					for _, gen in ipairs(gens:GetChildren()) do
						if gen:IsA("Model") and not isFinished(gen) and not isBusy(gen) then
							local obj = getPromptPart(gen)

							if obj then
								local d = (root.Position - obj.Position).Magnitude

								if d < dist then
									dist = d
									closest = gen
								end
							end
						end
					end

					if closest then
						processGenerator(closest)
					end
				end
			end

			task.wait(.25)
		end
	end)

	return {
		features = {
			{type = "section", name = "Generators"},
			{
				type = "toggle",
				name = "Auto Gens",
				default = false,
				callback = function(v)
					state.autoGens = v
					ctx.notify(v and "Auto Gens ON" or "Auto Gens OFF")
				end,
			},
			{
				type = "toggle",
				name = "Auto Teleport",
				default = true,
				callback = function(v)
					state.autoTeleport = v
				end,
			},
			{type = "section", name = "Skillchecks"},
			{
				type = "toggle",
				name = "Auto Skillcheck",
				default = false,
				callback = function(v)
					state.autoSkillcheck = v
					ctx.notify(v and "Auto Skillcheck ON" or "Auto Skillcheck OFF")
				end,
			},
		},
	}
end
