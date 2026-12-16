--hiiiiy
return function(ctx)
	local Players = game:GetService("Players")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local VirtualInputManager = game:GetService("VirtualInputManager")
	local RunService = game:GetService("RunService")
	local plr = Players.LocalPlayer

	local state = {
		autoGens = false,
		autoSkillcheck = false,
		autoTeleport = true,
		genTimeout = 60
	}

	local function getRoot()
		return plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
	end

	local function isGen(v)
		if not v:IsA("Model") then return false end
		local stats = v:FindFirstChild("Stats")
		return stats
			and stats:FindFirstChild("CurrentAmount")
			and stats:FindFirstChild("RequiredAmount")
			and v:FindFirstChild("Prompt")
	end

	local function getGenerators()
		local t = {}
		for _, v in ipairs(workspace:GetDescendants()) do
			if isGen(v) then
				table.insert(t, v)
			end
		end
		return t
	end

	local function isFinished(gen)
		local stats = gen.Stats
		local cur = stats.CurrentAmount
		local req = stats.RequiredAmount
		local done = stats:FindFirstChild("Completed")

		return (req.Value > 0 and cur.Value >= req.Value)
			or (done and done.Value)
	end

	local function getSlot(gen)
		local stats = gen.Stats

		for i = 1, 8 do
			local name = i == 1 and "Prompt" or "Prompt" .. i
			local activeName = i == 1 and "ActivePlayer" or "ActivePlayer" .. i
			local obj = gen:FindFirstChild(name)
			local active = stats:FindFirstChild(activeName)

			if obj then
				local att = obj:FindFirstChild("Attachment")
				local pp = att and att:FindFirstChildOfClass("ProximityPrompt")

				if pp and pp.Enabled and (not active or not active.Value or active.Value == plr.Character) then
					return obj, pp, active
				end
			end
		end
	end

	local function getAnySlot(gen)
		for i = 1, 8 do
			local name = i == 1 and "Prompt" or "Prompt" .. i
			local obj = gen:FindFirstChild(name)

			if obj then
				local att = obj:FindFirstChild("Attachment")
				local pp = att and att:FindFirstChildOfClass("ProximityPrompt")

				if pp then
					return obj
				end
			end
		end
	end

	local function getDist(gen)
		local root = getRoot()
		local obj = getAnySlot(gen)

		if not root or not obj then
			return math.huge
		end

		return (root.Position - obj.Position).Magnitude
	end

	local function processGen(gen)
		if isFinished(gen) then return end

		local obj, pp = getSlot(gen)
		if not obj or not pp then return end

		local root = getRoot()
		if not root then return end

		if state.autoTeleport then
			root.CFrame = obj.CFrame * CFrame.new(0, 0, 2)
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
			task.wait(.3)
		end

		fireproximityprompt(pp)

		local start = tick()

		while state.autoGens and gen.Parent and tick() - start < 3 do
			local char = plr.Character
			local decoding = char and char:FindFirstChild("Decoding")

			if decoding and decoding.Value == gen then
				break
			end

			task.wait(.1)
		end

		local char = plr.Character
		local decoding = char and char:FindFirstChild("Decoding")

		if not decoding or decoding.Value ~= gen then
			return
		end

		while state.autoGens and gen.Parent and not isFinished(gen) do
			if decoding.Value ~= gen then
				return
			end

			task.wait(.2)
		end
	end

	local skillchecks
	local tapping = false

	pcall(function()
		local HudPort = require(ReplicatedStorage.SharedUtils.HudPort)
		skillchecks = HudPort.get("Skillchecks")
	end)

	RunService.RenderStepped:Connect(function()
		if not state.autoSkillcheck or not skillchecks then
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
			VirtualInputManager:SendMouseButtonEvent(0, 0, 0, true, game, 0)
			VirtualInputManager:SendMouseButtonEvent(0, 0, 0, false, game, 0)
		end
	end)

	task.spawn(function()
		while task.wait(.25) do
			if not state.autoGens then
				continue
			end

			local char = plr.Character
			local decoding = char and char:FindFirstChild("Decoding")

			if decoding and decoding.Value then
				continue
			end

			local closest
			local closestDist = math.huge

			for _, gen in ipairs(getGenerators()) do
				if not isFinished(gen) then
					local _, pp = getSlot(gen)

					if pp then
						local d = getDist(gen)

						if d < closestDist then
							closest = gen
							closestDist = d
						end
					end
				end
			end

			if closest then
				processGen(closest)
			end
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
				end
			},
			{
				type = "toggle",
				name = "Auto Teleport",
				default = true,
				callback = function(v)
					state.autoTeleport = v
				end
			},
			{type = "section", name = "Skillchecks"},
			{
				type = "toggle",
				name = "Auto Skillcheck",
				default = false,
				callback = function(v)
					state.autoSkillcheck = v
					ctx.notify(v and "Auto Skillcheck ON" or "Auto Skillcheck OFF")
				end
			}
		}
	}
end
