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

    -- SKILL CHECK LOGIC
    
    local function detectSkillCheckType()
        -- We look for clues in the ReplicatedStorage events or UI to determine type
        local events = ReplicatedStorage:FindFirstChild("Events")
        if not events then return "unknown" end
        
        -- Often the skill check type is sent via an event before it starts
        -- Check if there's a specific event for skill check updates that might contain metadata
        local skillcheckEvent = events:FindFirstChild("SkillcheckUpdate")
        if skillcheckEvent then
            -- We can't easily read the 'type' from the server without listening to every call,
            -- but we can infer from the UI elements present during the check.
            return inferFromUI()
        end
        return "unknown"
    end

    local function inferFromUI()
        local playerGui = LocalPlayer:WaitForChild("PlayerGui")
        local hasCircle = false
        local hasTreadmill = false
        local hasHorizontal = false

        for _, gui in ipairs(playerGui:GetChildren()) do
            for _, d in ipairs(gui:GetDescendants()) do
                local name = d.Name:lower()
                if d:IsA("ImageLabel") or d:IsA("TextLabel") then
                    if name:find("circle") or name:find("target") then hasCircle = true end
                    if name:find("treadmill") or name:find("tap") then hasTreadmill = true end
                    if name:find("zone") or name:find("judge") or name:find("slider") then hasHorizontal = true end
                end
            end
        end

        if hasCircle then return "circle" end
        if hasTreadmill then return "treadmill" end
        if hasHorizontal then return "horizontal" end
        return "horizontal" -- Default fallback
    end

    local function handleSkillCheck(type)
        if type == "horizontal" then
            -- Strategy: Click the center of the screen or the judge line if visible
            -- Or just spam click rapidly as horizontal checks often accept fast inputs
            local x, y = UDim2.new(0.5, 0, 0.5, 0)
            VirtualInputManager:SendMouseButtonEvent(0, 0, 0, true, game, 0)
            VirtualInputManager:SendMouseButtonEvent(0, 0, 0, false, game, 0)
        
        elseif type == "treadmill" then
            -- Strategy: Rapid tap
            VirtualInputManager:SendMouseButtonEvent(0, 0, 0, true, game, 0)
            VirtualInputManager:SendMouseButtonEvent(0, 0, 0, false, game, 0)
            
        elseif type == "circle" then
            -- Strategy: Try to find the circle UI element and click its center
            local playerGui = LocalPlayer:WaitForChild("PlayerGui")
            for _, gui in ipairs(playerGui:GetChildren()) do
                for _, d in ipairs(gui:GetDescendants()) do
                    local n = d.Name:lower()
                    if (n:find("circle") or n:find("target")) and d:IsA("ImageButton") and d.Visible then
                        local absX = d.AbsolutePosition.X + d.AbsoluteSize.X / 2
                        local absY = d.AbsolutePosition.Y + d.AbsoluteSize.Y / 2
                        VirtualInputManager:SendMouseButtonEvent(absX, absY, 0, true, game, 0)
                        VirtualInputManager:SendMouseButtonEvent(absX, absY, 0, false, game, 0)
                        return
                    end
                end
            end
            -- Fallback: Click center
            VirtualInputManager:SendMouseButtonEvent(0, 0, 0, true, game, 0)
            VirtualInputManager:SendMouseButtonEvent(0, 0, 0, false, game, 0)
            
        else
            -- Generic fallback: Spam click
            VirtualInputManager:SendMouseButtonEvent(0, 0, 0, true, game, 0)
            VirtualInputManager:SendMouseButtonEvent(0, 0, 0, false, game, 0)
        end
    end

    local function setupSkillcheck()
        if state.skillcheckBound then return end
        state.skillcheckBound = true

        local events = ReplicatedStorage:FindFirstChild("Events")
        local skillcheck = events and events:FindFirstChild("SkillcheckUpdate")
        
        if skillcheck then
            skillcheck.OnClientEvent:Connect(function(data)
                if not state.autoSkillcheck then return end
                
                -- Determine type based on incoming data or UI inference
                local skType = "horizontal"
                if data and type(data) == "table" and data.type then
                    skType = data.type
                else
                    skType = detectSkillCheckType()
                end

                state.currentSkillCheckType = skType
                state.lastSkillCheckTime = os.clock()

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
