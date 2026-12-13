return function(ctx)
	local Players = game:GetService("Players")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local VirtualInputManager = game:GetService("VirtualInputManager")
	local RunService = game:GetService("RunService")
	local Workspace = game:GetService("Workspace")
	local LocalPlayer = Players.LocalPlayer

	local state = {
		autoGens = false,
		autoSkillcheck = false,
		autoTeleport = true,
		teleportOffset = 3,
		finishedAttr = "Done",
		skillcheckBound = false,
		genTimeout = 60,
	}

	local function getRoot()
		local char = LocalPlayer.Character
		return char and char:FindFirstChild("HumanoidRootPart")
	end

	local function getGenerators()
		local room = Workspace:FindFirstChild("CurrentRoom")
		return room and room:FindFirstChild("Generators")
	end

	local function getPromptAttachment(model)
		local prompt = model:FindFirstChild("Prompt")
		return prompt and prompt:FindFirstChild("Attachment")
	end

	local function getProximityPrompt(model)
		local a = getPromptAttachment(model)
		return a and a:FindFirstChildOfClass("ProximityPrompt")
	end

	local function isFinished(gen)
		if gen:GetAttribute(state.finishedAttr) then return true end
		local stats = gen:FindFirstChild("Stats")
		local done = stats and stats:FindFirstChild("Completed")
		return done ~= nil and done.Value == true
	end

	local function isBusy(gen)
		local stats = gen:FindFirstChild("Stats")
		local active = stats and stats:FindFirstChild("ActivePlayer")
		if not active or not active.Value then return false end
		return active.Value ~= LocalPlayer.Character
	end

	local function teleportTo(gen)
		local root = getRoot()
		if not root then return false end
		local anchor = getPromptAttachment(gen)
			or gen.PrimaryPart
			or gen:FindFirstChildWhichIsA("BasePart")
		if not anchor then return false end
		local target = anchor.Position
		local pos = target - anchor.CFrame.LookVector * state.teleportOffset
		root.CFrame = CFrame.lookAt(pos, target)
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		return true
	end

	local function firePrompt(pp)
		if fireproximityprompt then
			pcall(fireproximityprompt, pp)
			return true
		end
		local ok = pcall(function()
			pp:InputHoldBegin()
			task.wait((pp.HoldDuration or 0) + 0.05)
			pp:InputHoldEnd()
		end)
		return ok
	end

	local function processGenerator(gen)
		if isFinished(gen) then
			gen:SetAttribute(state.finishedAttr, true)
			return false
		end
		if isBusy(gen) then return false end

		if state.autoTeleport then
			teleportTo(gen)
			task.wait(0.15)
		end

		if isFinished(gen) then
			gen:SetAttribute(state.finishedAttr, true)
			return false
		end

		local pp = getProximityPrompt(gen)
		if not pp or not pp.Enabled then return false end

		local root = getRoot()
		local anchor = getPromptAttachment(gen)
		if root and anchor
			and (root.Position - anchor.Position).Magnitude
			> (pp.MaxActivationDistance + 2) then
			return false
		end

		firePrompt(pp)

		local start = os.clock()
		local stats = gen:FindFirstChild("Stats")
		local completed = stats and stats:FindFirstChild("Completed")

		while os.clock() - start < state.genTimeout do
			if completed and completed.Value then
				gen:SetAttribute(state.finishedAttr, true)
				return true
			end
			if isBusy(gen) then return false end
			task.wait(0.2)
		end
		return false
	end

	task.spawn(function()
		while true do
			task.wait(0.4)
			if not state.autoGens then continue end
			local folder = getGenerators()
			if not folder then continue end
			for _, gen in ipairs(folder:GetChildren()) do
				if gen:IsA("Model") then
					if processGenerator(gen) then
						task.wait(0.3)
						break
					end
				end
			end
		end
	end)

	local function setupSkillcheck()
		if state.skillcheckBound then return end
		state.skillcheckBound = true

		local events = ReplicatedStorage:FindFirstChild("Events")
		local skillcheck = events and events:FindFirstChild("SkillcheckUpdate")
		if skillcheck then
			skillcheck.OnClientEvent:Connect(function()
				if not state.autoSkillcheck then return end
				task.spawn(function()
					pcall(skillcheck.FireServer, skillcheck, true)
					task.wait(0.01)
					pcall(skillcheck.FireServer, skillcheck, "Perfect")
					task.wait(0.01)
					pcall(skillcheck.FireServer, skillcheck, 1)
				end)
			end)
		end

		local playerGui = LocalPlayer:WaitForChild("PlayerGui")
		local lastClick = 0
		RunService.Heartbeat:Connect(function()
			if not state.autoSkillcheck then return end
			if os.clock() - lastClick < 0.1 then return end
			for _, gui in ipairs(playerGui:GetChildren()) do
				for _, d in ipairs(gui:GetDescendants()) do
					if d:IsA("TextButton") or d:IsA("ImageButton") then
						local n = d.Name:lower()
						if (n:find("hit") or n:find("skill") or n:find("success"))
							and d.Visible and d.AbsoluteSize.X > 10 then
							local x = d.AbsolutePosition.X + d.AbsoluteSize.X / 2
							local y = d.AbsolutePosition.Y + d.AbsoluteSize.Y / 2
							pcall(function()
								VirtualInputManager:SendMouseButtonEvent(
									x, y, 0, true, game, 0)
								VirtualInputManager:SendMouseButtonEvent(
									x, y, 0, false, game, 0)
							end)
							lastClick = os.clock()
							return
						end
					end
				end
			end
		end)
	end

	setupSkillcheck()

	return {
		features = {
			{ type = "section", name = "Auto Gens" },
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
				callback = function(on) state.autoTeleport = on end,
			},
			{
				type = "slider",
				name = "Teleport Offset",
				min = 1, max = 8, default = 3, increment = 1,
				callback = function(v) state.teleportOffset = v end,
			},
			{ type = "section", name = "Skillcheck" },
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
