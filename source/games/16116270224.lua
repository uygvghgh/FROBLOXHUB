--gu
return function(ctx)
    local Players = game:GetService("Players")
    local ReplicatedStorage = game:GetService("ReplicatedStorage")
    local VirtualInputManager = game:GetService("VirtualInputManager")
    local RunService = game:GetService("RunService")
    local Workspace = game:GetService("Workspace")
    local UserInputService = game:GetService("UserInputService")
    local LocalPlayer = Players.LocalPlayer

    local state = {
        autoGens = false,
        autoSkillcheck = false,
        autoTeleport = true,
        teleportOffset = 3,
        finishedAttr = "Done",
        skillcheckBound = false,
        genTimeout = 60,
        -- Skillcheck specific state
        currentSkillCheckType = nil, -- "horizontal", "treadmill", "circle", "stealthlock"
        lastSkillCheckTime = 0,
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
        local anchor = getPromptAttachment(gen) or gen.PrimaryPart or gen:FindFirstChildWhichIsA("BasePart")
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
        if root and anchor and (root.Position - anchor.Position).Magnitude > (pp.MaxActivationDistance + 2) then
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
                    -- Small delay to ensure UI is ready
                    task.wait(0.05)
                    
                    -- Send initial trigger
                    pcall(skillcheck.FireServer, skillcheck, true)
                    task.wait(0.01)
                    
                    -- Execute visual interaction
                    handleSkillCheck(skType)
                    
                    task.wait(0.01)
                    pcall(skillcheck.FireServer, skillcheck, "Perfect")
                    task.wait(0.01)
                    pcall(skillcheck.FireServer, skillcheck, 1)
                end)
            end)
        end

        -- Fallback UI-based detection loop if events are missed
        local lastDetectedType = nil
        RunService.Heartbeat:Connect(function()
            if not state.autoSkillcheck then return end
            
            local detected = detectSkillCheckType()
            if detected ~= lastDetectedType then
                lastDetectedType = detected
                state.currentSkillCheckType = detected
            end
        end)
    end

    setupSkillcheck()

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
