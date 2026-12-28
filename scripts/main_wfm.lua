-- Register the behaviour
-- for future self, replace the shit inside behaviour with the file name, idiot.
-- the current version of this so far i lowkey lost count so ill call this version 11/22/2026 or version november 22, stupid i know but it works ig
behaviour("main_wfm")

local hitCache = {}
local playerPartCache = {}
local createdWeapCache = {}

local Euler = Quaternion.Euler
local sin = Mathf.sin

local is_zooming = false
local is_slow_walk = false

local current_fieldofview = 90
local designated_fieldofview = 90

local secondary_aim_variant = 0
local pushback = 0

local weapon_stance = 0

local canted_key = KeyCode.H
local overhead_key = KeyCode.Y
local highready_key = KeyCode.O
local lowready_key = KeyCode.K
local arma_zoom_key = KeyCode.T
local slowwalk_key = KeyCode.LeftAlt
local rotate_weapon_key = KeyCode.J

local allow_always_checking = false

-- Called once when the Ravenscript component is instantiated.
function main_wfm:Start()
	-- set stuff
	self.enabledWFM = true
	self:setupBaseSettings()
	allow_always_checking = self.script.mutator.GetConfigurationBool("allow_always_checking")

	-- listen for on spawn in order to reset values affected by previous battles
	GameEvents.onActorSpawn.AddListener(self, "onSpawn")

	-- debug
	--print("Debug version [NUMBER HERE]")
end

-- Called once every frame. The bulk of all game logic goes here.
function main_wfm:Update()
	if self.enabledWFM == false then
		return
	end

	if self.character == nil then
		return
	end

	if self.character.isDead == true then
		return
	end

	if self:returnVehicleStatus() == true then
		return
	end

	local actWeap = self.character.activeWeapon
	if actWeap == nil then
		return
	end

	local currentWeaponName = tostring(actWeap.weaponEntry.name)
	local zoomAmountFieldOfView = self.settings.default_fieldofview - self.settings.zoom_amount
	local banOverheadnCantedAllowDefaultWeapFOV = self.settings.ban_co_useaimz[currentWeaponName]

	PlayerCamera.activeCamera.fieldOfView = current_fieldofview
	if current_fieldofview ~= designated_fieldofview then
		current_fieldofview = lerp(current_fieldofview, designated_fieldofview, Time.deltaTime * self.settings.zoom_speed)
	end

	if banOverheadnCantedAllowDefaultWeapFOV == currentWeaponName then
		if self.character.isAiming == true then
			designated_fieldofview = actWeap.aimFov
		else
			if is_zooming == true then
				designated_fieldofview = zoomAmountFieldOfView
			else
				designated_fieldofview = self.settings.default_fieldofview
			end
		end
	else
		if is_zooming == true then
			designated_fieldofview = zoomAmountFieldOfView
		else
			designated_fieldofview = self.settings.default_fieldofview
		end
	end

	if self.settings.allow_arma_zoom == true and Input.GetKeyDown(arma_zoom_key) then
		is_zooming = not is_zooming
	end

	self:viewmodelUpdatingOffsets()

	if self.settings.allow_slow_walk == true then
		self:slowWalk()
	end

	if self.settings.enable_co ~= 0 then
		self:specializedAiming()

		if self.character.isAiming == true then
			if secondary_aim_variant == 1 and banOverheadnCantedAllowDefaultWeapFOV ~= currentWeaponName then
				self.offset.curPos = self.offset.overhead.pos
				self.offset.curRot = self.offset.overhead.rot

			elseif secondary_aim_variant == -1 and banOverheadnCantedAllowDefaultWeapFOV ~= currentWeaponName then
				self.offset.curPos = self.offset.canted.pos
				self.offset.curRot = self.offset.canted.rot

			else
				self.offset.curPos = self.offset.aim.pos
				self.offset.curRot = self.offset.aim.rot

			end
		else
			self.offset.curPos = self.offset.idle.pos
			self.offset.curRot = self.offset.idle.rot

		end
	else
		if self.character.isAiming == true then
			self.offset.curPos = self.offset.aim.pos
			self.offset.curRot = self.offset.aim.rot

		else
			self.offset.curPos = self.offset.idle.pos
			self.offset.curRot = self.offset.idle.rot

		end
	end

	if self.settings.enable_hl_ready ~= 0 then
		self:weaponStances()

		if weapon_stance == 1 and self.character.isAiming == false then
			self.offset.high_low_ready.current.pos = self.offset.high_low_ready.highready.pos
			self.offset.high_low_ready.current.rot = self.offset.high_low_ready.highready.rot

		elseif weapon_stance == -1 and self.character.isAiming == false then
			self.offset.high_low_ready.current.pos = self.offset.high_low_ready.lowready.pos
			self.offset.high_low_ready.current.rot = self.offset.high_low_ready.lowready.rot

		else
			self.offset.high_low_ready.current.pos = Vector3(0, 0, 0)
			self.offset.high_low_ready.current.rot = Vector3(0, 0, 0)

		end
	end

	-- debugging purposes n shit
	--print("RAHH this is my stance " .. tostring(self.character.stance))
end

-- Called every frame after animations and game logic update
function main_wfm:LateUpdate()
	-- necessary checks
	if self.enabledWFM == false then
		return
	end

	if self.character == nil then
		return
	end

	if self.character.isDead == true then
		return
	end

	if self:returnVehicleStatus() == true then
		return
	end

	local actWeap = self.character.activeWeapon
	if actWeap == nil then
		return
	end

	if allow_always_checking == true then
		local checkParent = actWeap.transform.parent.transform
		if checkParent.name ~= "Weapon_Node_3D" then
			self:createWeaponNode(actWeap)
		end
	end
	
	local playerVelocity = self.character.velocity.magnitude
	local getMouse = Vector2(Input.GetAxisRaw("Mouse X"), Input.GetAxisRaw("Mouse Y"))

	if self.character.isSprinting == true then
		self.offset.sprint.current.pos = self.offset.sprint.pos
		self.offset.sprint.current.rot = self.offset.sprint.rot
	else
		self.offset.sprint.current.pos = Vector3(0, 0, 0)
		self.offset.sprint.current.rot = Vector3(0, 0, 0)
	end

	if playerVelocity > 0 then -- bobbing
		local bobX = sin(Time.time * self.settings.bobbing_frequency) * playerVelocity
		local vel = Player.actor.velocity
		local right = PlayerCamera.activeCamera.transform.right
		local lateralSpeed = 0

		if self.settings.allow_lean_lr == true then
			lateralSpeed = Vector3.Dot(vel, -right) * self.settings.amount_lr_lean
		end

		if self.character.isSprinting == true then
			self.offset.bobbing.current.pos = Vector3(0, 0, 0)
			self.offset.bobbing.current.rot = Vector3(0, bobX, lateralSpeed)
		else
			self.offset.bobbing.current.pos = Vector3(0, 0, 0)
			self.offset.bobbing.current.rot = Vector3(0, 0, lateralSpeed)
		end
	else
		self.offset.bobbing.current.pos = Vector3(0, 0, 0)
		self.offset.bobbing.current.rot = Vector3(0, 0, 0)
	end

	if self.settings.allow_deadzone == true then
		local deadzone_mutiplier = self.settings.deadzone_aim_multiplier
		if deadzone_mutiplier == 0 then
			deadzone_mutiplier = self.settings.deadzone_multiplier
		else
			if self.character.isAiming == false then
				mutiplier = self.settings.deadzone_multiplier
			end
		end

		if self.character.isAiming == true and self.settings.allow_deadzone_aim == false then
			self.offset.deadzone = Vector2(0, 0)
		else
			if self.settings.is_weapon_rotating == false then
				self.offset.deadzone = self.offset.deadzone + Vector2(-getMouse.y * deadzone_mutiplier, getMouse.x * deadzone_mutiplier)
			end
		end

		-- TODO: IN FUTURE UPDATE, FIX THIS, SO YOU CAN HAVE DEADZONE LIMIT AT 0 AND DEADZONE AIM LIMIT AT 15 AND IT'LL WORK FINE
		if self.settings.allow_deadzone_aim == true then
			if self.offset.deadzone.magnitude <= self.settings.deadzone_aim_limit then
				self.offset.prevAimDeadzoneOffset = self.offset.deadzone
			else
				if self.character.isAiming == true then
					self.offset.deadzone = self.offset.prevAimDeadzoneOffset
				end
			end
		end

		if self.offset.deadzone.magnitude > self.settings.deadzone_limit then
			self.offset.deadzone = self.offset.prevDeadzoneOffset
		else
			self.offset.prevDeadzoneOffset = self.offset.deadzone
		end
	end

	if self.settings.allow_sway == true and self.settings.is_weapon_rotating == false then
		self.offset.sway = self.offset.sway + Vector2(getMouse.x * self.settings.sway_multiplier, getMouse.y * self.settings.sway_multiplier)
		self.offset.sway = Vector2.Lerp(self.offset.sway, Vector2(0, 0), Time.deltaTime * 25)
	end

	if self.settings.allow_weapon_collision == true then
		local target = RaycastTarget.ProjectileHit
		local ray = Ray(PlayerCamera.activeCamera.transform.position, Player.actor.activeWeapon.transform.forward)
		local hit = Physics.Raycast(ray, 0.8, target)

		if hit then
			local actor = hit.collider.gameObject:GetComponentInParent(Actor)

			if hitCache[hit.transform.name] ~= nil then
				if playerPartCache[hit.transform.name] == nil then
					--print("passed player check")
					pushback = hit.distance - 0.8
				end
			else
				hitCache[hit.transform.name] = hit
				if actor ~= nil and actor.isBot == false then
					--print("oh is player! "..hit.transform.name)
					playerPartCache[hit.transform.name] = hit
				end
			end
		else
			pushback = 0
		end
	end

	-- coding this at 4 in the morning does things to you
	if self.settings.allow_weapon_rotate == true then
		-- nleh shit here
		if Input:GetKeyDown(rotate_weapon_key) then
			self.settings.is_weapon_rotating = not self.settings.is_weapon_rotating
			Player.allowMouseLook = not self.settings.is_weapon_rotating
		end

		if self.character.isFallenOver == true or self.character.isSeated == true or self.character.isOnLadder == true or self.character.isDead == true then
			self.settings.is_weapon_rotating = false
			Player.allowMouseLook = true
		end

		-- retard
		if self.settings.is_weapon_rotating == true then
			self.offset.weapon_rotate.pos = self.offset.weapon_rotate.pos + Vector3(-getMouse.x * 0.5 / 12, -getMouse.y * 3 / 23, 0)
			self.offset.weapon_rotate.rot = self.offset.weapon_rotate.rot + Vector3(-getMouse.y * 25 / 2, getMouse.x * 25 / 2, 0)
			self.offset.deadzone = Vector2(0, 0)
			
			-- rotation
			if self.offset.weapon_rotate.rot.magnitude > 75 then
				self.offset.weapon_rotate.rot = self.offset.weapon_rotate.prevOffset.rot
			else
				self.offset.weapon_rotate.prevOffset.rot = self.offset.weapon_rotate.rot
			end

			-- position
			if self.offset.weapon_rotate.pos.magnitude > 0.5 then
				self.offset.weapon_rotate.pos = self.offset.weapon_rotate.prevOffset.pos
			else
				self.offset.weapon_rotate.prevOffset.pos = self.offset.weapon_rotate.pos
			end
		else
			self.offset.weapon_rotate.pos = Vector3(0, 0, 0)
			self.offset.weapon_rotate.rot = Vector3(0, 0, 0)
		end

		--print(self.settings.is_weapon_rotating)
	end
end

-- Called when the ScriptedBehaviour is destroyed
function main_wfm:OnDestroy()
	-- reset stuff
	self:setupBaseSettings()
	self.enabledWFM = false
end

-- sets up base things for the player
function main_wfm:setupBaseSettings()
	self.character = Player.actor -- acquire player actor

	self.settings = {
		default_fieldofview = 100,

		enable_co = 0,
		enable_hl_ready = 0,

		allow_arma_zoom = true,
		zoom_amount = 30,
		zoom_speed = 12,

		allow_sprint_anims = true,
		bobbing_frequency = 12,

		allow_lean_lr = true,
		amount_lr_lean = 1,

		allow_slow_walk = true,
		slow_walk_speed = 0.6,

		allow_deadzone = true,
		allow_deadzone_aim = false,
		deadzone_limit = 25,
		deadzone_aim_limit = 8,
		deadzone_multiplier = 27,
		deadzone_aim_multiplier = 8,

		allow_sway = true,
		sway_multiplier = 3.5,

		allow_weapon_collision = true,
		lower_upon_collision = true,
		weapon_upwards_collision = 0,
		weapon_rights_collision = 0,

		allow_weapon_rotate = true,
		is_weapon_rotating = false,
	}
	
	self.offset = {
		curPos = Vector3(0, 0, 0),
		curRot = Vector3(0, 0, 0),

		idle = {
			pos = Vector3(-0.065, -0.025, -0.055),
			rot = Vector3(0, 0, 2),
		},

		sprint = {
			current = {
				pos = Vector3(0, 0, 0),
				rot = Vector3(0, 0, 0)
			},

			pos = Vector3(0.25, 0, -0.076),
			rot = Vector3(0, -6, 2),
		},

		bobbing = {
			current = {
				pos = Vector3(0, 0, 0),
				rot = Vector3(0, 0, 0)
			},
			sprint = {
				vertical = 6,
				horizontal = 12,
			},
			walk = {
				vertical = 6,
				horizontal = 12,
			},
		},

		aim = {
			pos = Vector3(0, 0, -0.076),
			rot = Vector3(0, 0, 0),
		},

		canted = {
			pos = Vector3(0, -0.1, 0),
			rot = Vector3(0, 0, 35),
		},

		overhead = {
			pos = Vector3(0.05, 0.21, -0.2),
			rot = Vector3(0, 0, 55),
		},

		high_low_ready = {
			current = {
				pos = Vector3(0, 0, 0),
				rot = Vector3(0, 0, 0)
			},

			highready = {
				pos = Vector3(0, -0.45, 0),
				rot = Vector3(-45, 0, 0),
			},
			
			lowready = {
				pos = Vector3(0, 0, 0),
				rot = Vector3(25, 0, 0),
			},
		},

		weapon_rotate = {
			prevOffset = {
				pos = Vector3(0, 0, 0),
				rot = Vector3(0, 0, 0),
			},

			pos = Vector3(0, 0, 0),
			rot = Vector3(0, 0, 0),
		},

		deadzone = Vector2(0, 0),
		prevDeadzoneOffset = Vector2(0, 0),
		prevAimDeadzoneOffset = Vector2(0, 0),
		sway = Vector2(0, 0),
	}

	self.offset.curPos = self.offset.idle.pos
	self.offset.curRot = self.offset.idle.rot

	self:setConfiguration()
end

-- in it's name, i'm just fucking lazy
function main_wfm:setConfiguration()
	-- setting up inputs here
	canted_key = KeyCode[self.script.mutator.GetConfigurationString("bind_canted")]
	overhead_key = KeyCode[self.script.mutator.GetConfigurationString("bind_overhead")]
	highready_key = KeyCode[self.script.mutator.GetConfigurationString("bind_highready")]
	lowready_key = KeyCode[self.script.mutator.GetConfigurationString("bind_lowready")]
	slowwalk_key = KeyCode[self.script.mutator.GetConfigurationString("bind_slowwalk")]
	arma_zoom_key = KeyCode[self.script.mutator.GetConfigurationString("bind_arma_zoom")]
	rotate_weapon_key = KeyCode[self.script.mutator.GetConfigurationString("bind_manipulation")]

	-- setting up base settings here
	self.settings.default_fieldofview = self.script.mutator.GetConfigurationInt("default_fieldofview")
	self.settings.ban_co_useaimz = self:parseWeaponString(self.script.mutator.GetConfigurationString("turn_off_cao_usedefaultzoom"))

	-- setting up aiming related settings here
	self.settings.enable_co = self.script.mutator.GetConfigurationDropdown("enabled_canted_overhead")
	
	-- setting up the arma style zoom
	self.settings.allow_arma_zoom = self.script.mutator.GetConfigurationBool("allow_arma_zoom")
	self.settings.zoom_amount = self.script.mutator.GetConfigurationInt("zoom_amount")
	self.settings.zoom_speed = self.script.mutator.GetConfigurationFloat("zoom_speed")

	-- setting up sprinting animations
	self.settings.allow_sprint_anims = self.script.mutator.GetConfigurationBool("allow_anim_sprinting")
	self.settings.bobbing_frequency = self.script.mutator.GetConfigurationFloat("bobbing_frequency")

	-- setting up walking (specifically more on bobbing lmao)
	self.settings.allow_lean_lr = self.script.mutator.GetConfigurationBool("allow_lean_lr")
	self.settings.amount_lr_lean = self.script.mutator.GetConfigurationFloat("amount_lr_lean")

	-- setting up slow walking
	self.settings.allow_slow_walk = self.script.mutator.GetConfigurationBool("allow_slow_walk")
	self.settings.slow_walk_speed = self.script.mutator.GetConfigurationRange("slow_walking_speed")

	-- setting up deadzone
	self.settings.allow_deadzone = self.script.mutator.GetConfigurationBool("allow_deadzone")
	self.settings.allow_deadzone_aim = self.script.mutator.GetConfigurationBool("allow_deadzone_aim")

	self.settings.deadzone_limit = self.script.mutator.GetConfigurationFloat("deadzone_limit")
	self.settings.deadzone_aim_limit = self.script.mutator.GetConfigurationFloat("deadzone_aim_limit")

	self.settings.deadzone_multiplier = self.script.mutator.GetConfigurationFloat("deadzone_multiplier")
	self.settings.deadzone_aim_multiplier = self.script.mutator.GetConfigurationFloat("deadzone_aim_multiplier")

	-- setting up sway
	self.settings.allow_sway = self.script.mutator.GetConfigurationBool("allow_sway")
	self.settings.sway_multiplier = self.script.mutator.GetConfigurationFloat("sway_multiplier")

	-- setting up high/low ready
	self.settings.enable_hl_ready = self.script.mutator.GetConfigurationDropdown("enabled_high_low_ready")

	-- setting up weapon collisions
	self.settings.allow_weapon_collision = self.script.mutator.GetConfigurationBool("allow_weapon_collision")
	self.settings.lower_upon_collision = self.script.mutator.GetConfigurationBool("lower_upon_collision")
	self.settings.weapon_upwards_collision = self.script.mutator.GetConfigurationInt("weapon_upwards_collision")
	self.settings.weapon_rights_collision = self.script.mutator.GetConfigurationInt("weapon_rights_collision")

	-- setting up weapon manipulation
	self.settings.allow_weapon_rotate = self.script.mutator.GetConfigurationBool("allow_weapon_manipulation")

	-- setting up offsets as a whole
	self.offset.idle.pos = Vector3(
		self.script.mutator.GetConfigurationFloat("idle_x_pos"),
		self.script.mutator.GetConfigurationFloat("idle_y_pos"),
		self.script.mutator.GetConfigurationFloat("idle_z_pos")
	)

	self.offset.idle.rot = Vector3(
		self.script.mutator.GetConfigurationFloat("idle_x_rot"),
		self.script.mutator.GetConfigurationFloat("idle_y_rot"),
		self.script.mutator.GetConfigurationFloat("idle_z_rot")
	)

	self.offset.aim.pos = Vector3(
		self.script.mutator.GetConfigurationFloat("aim_x_pos"),
		self.script.mutator.GetConfigurationFloat("aim_y_pos"),
		self.script.mutator.GetConfigurationFloat("aim_z_pos")
	)

	self.offset.aim.rot = Vector3(
		self.script.mutator.GetConfigurationFloat("aim_x_rot"),
		self.script.mutator.GetConfigurationFloat("aim_y_rot"),
		self.script.mutator.GetConfigurationFloat("aim_z_rot")
	)

	self.offset.canted.pos = Vector3(
		self.script.mutator.GetConfigurationFloat("canted_x_pos"),
		self.script.mutator.GetConfigurationFloat("canted_y_pos"),
		self.script.mutator.GetConfigurationFloat("canted_z_pos")
	)

	self.offset.canted.rot = Vector3(
		self.script.mutator.GetConfigurationFloat("canted_x_rot"),
		self.script.mutator.GetConfigurationFloat("canted_y_rot"),
		self.script.mutator.GetConfigurationFloat("canted_z_rot")
	)

	self.offset.overhead.pos = Vector3(
		self.script.mutator.GetConfigurationFloat("overhead_x_pos"),
		self.script.mutator.GetConfigurationFloat("overhead_y_pos"),
		self.script.mutator.GetConfigurationFloat("overhead_z_pos")
	)

	self.offset.overhead.rot = Vector3(
		self.script.mutator.GetConfigurationFloat("overhead_x_rot"),
		self.script.mutator.GetConfigurationFloat("overhead_y_rot"),
		self.script.mutator.GetConfigurationFloat("overhead_z_rot")
	)

	self.offset.sprint.pos = Vector3(
		self.script.mutator.GetConfigurationFloat("sprint_x_pos"),
		self.script.mutator.GetConfigurationFloat("sprint_y_pos"),
		self.script.mutator.GetConfigurationFloat("sprint_z_pos")
	)

	self.offset.sprint.rot = Vector3(
		self.script.mutator.GetConfigurationFloat("sprint_x_rot"),
		self.script.mutator.GetConfigurationFloat("sprint_y_rot"),
		self.script.mutator.GetConfigurationFloat("sprint_z_rot")
	)

	self.offset.high_low_ready.highready.pos = Vector3(
		self.script.mutator.GetConfigurationFloat("highready_x_pos"),
		self.script.mutator.GetConfigurationFloat("highready_y_pos"),
		self.script.mutator.GetConfigurationFloat("highready_z_pos")
	)

	self.offset.high_low_ready.highready.rot = Vector3(
		self.script.mutator.GetConfigurationFloat("highready_x_rot"),
		self.script.mutator.GetConfigurationFloat("highready_y_rot"),
		self.script.mutator.GetConfigurationFloat("highready_z_rot")
	)

	self.offset.high_low_ready.lowready.pos = Vector3(
		self.script.mutator.GetConfigurationFloat("lowready_x_pos"),
		self.script.mutator.GetConfigurationFloat("lowready_y_pos"),
		self.script.mutator.GetConfigurationFloat("lowready_z_pos")
	)

	self.offset.high_low_ready.lowready.rot = Vector3(
		self.script.mutator.GetConfigurationFloat("lowready_x_rot"),
		self.script.mutator.GetConfigurationFloat("lowready_y_rot"),
		self.script.mutator.GetConfigurationFloat("lowready_z_rot")
	)
end

-- player actor spawning gets handled here
function main_wfm:onSpawn(actor)
	if actor.isPlayer == false then
		return
	end

	if self.enabledWFM == false then
		return
	end

	-- set up shiet (updating purposes)
	self.character = actor
	self:setupBaseSettings()

	local weaponSlots = self.character.weaponSlots

	-- check every single weapon
	-- NOTE TO SELF: this is just to tryn  iouhhhhh be more performant since weapon setup is always being called every frame which isn't good
	for i, weapon in pairs(weaponSlots) do
		self:createWeaponNode(weapon)
	end

	-- reset shit
	is_zooming = false
	is_slow_walk = false

	self.settings.is_weapon_rotating = false
	Player.allowMouseLook = true

	current_fieldofview = 90
	designated_fieldofview = 90

	secondary_aim_variant = 0
	pushback = 0

	weapon_stance = 0
end

-- handles everything regarding slow wlaking
function main_wfm:slowWalk()
	if self:restrictWhenSlowWalk() == true then
		if self.character.speedMultiplier ~= 1 then
			self.character.speedMultiplier = 1
		end

		if is_slow_walk == true then
			is_slow_walk = false
		end
		return
	end

	-- main shit
	if not Input:GetKeyDown(slowwalk_key) then
		return
	end
				
	is_slow_walk = not is_slow_walk
	
	if is_slow_walk == true then
		self.character.speedMultiplier = self.settings.slow_walk_speed
	else
		self.character.speedMultiplier = 1
	end
end

function main_wfm:createWeaponNode(weap)
	-- creating the node
	local deadzoneNode = GameObject.instantiate(self.targets.handle, weap.transform.parent.transform)
	local handleNode = GameObject.instantiate(self.targets.handle, deadzoneNode.transform)
	deadzoneNode.name = "Deadzone_Node_3D"
	handleNode.name = "Weapon_Node_3D"

	-- setting up positions/rotations
	deadzoneNode.transform.rotation = weap.transform.rotation
	deadzoneNode.transform.position = weap.transform.position

	handleNode.transform.rotation = weap.transform.rotation
	handleNode.transform.position = weap.transform.position
	weap.transform.parent = handleNode.transform

	createdWeapCache[weap.transform.name] = weap.transform.name

	if self.settings.allow_weapon_rotate == true then
		local muzzleNode = GameObject.instantiate(self.targets.handle, deadzoneNode.transform.parent.transform)
		muzzleNode.transform.rotation = weap.transform.rotation
		muzzleNode.transform.position = weap.transform.position
		muzzleNode.name = "FAGGOT"

		deadzoneNode.transform.parent = muzzleNode.transform

		print("Handle")
		print(muzzleNode.transform.name)
		print(deadzoneNode.transform.parent.name)
	end

	--[[
	code from the character wfm converted to weapon to check whats inside of weapon
	for i = 0, weap.transform.childCount - 1 do
		local child = weap.transform.GetChild(i)
		local childObj = child.gameObject.transform
		print(childObj.transform.name)
	end
	]]
	
	-- debug purposes
	--print("Creating weapon setup")
end

function main_wfm:specializedAiming()
	if Input.GetKeyDown(overhead_key) and self.settings.enable_co ~= 1 then
		if secondary_aim_variant ==  1 then
			secondary_aim_variant = 0
		else
			secondary_aim_variant = 1
		end
	end

	if Input.GetKeyDown(canted_key) and self.settings.enable_co ~= 2 then
		if secondary_aim_variant == -1 then
			secondary_aim_variant = 0
		else
			secondary_aim_variant = -1
		end
	end
end

function main_wfm:weaponStances()
	if Input.GetKeyDown(highready_key) and self.settings.enable_hl_ready ~= 1 then
		if weapon_stance == 1 then
			weapon_stance = 0
		else
			weapon_stance = 1
		end
	elseif Input.GetKeyDown(lowready_key) and self.settings.enable_hl_ready ~= 2 then
		if weapon_stance == -1 then
			weapon_stance = 0
		else
			weapon_stance = -1
		end
	end
end

function main_wfm:viewmodelUpdatingOffsets()
	local actWeap = self.character.activeWeapon
	local handleNode = actWeap.transform.parent
	local deadzoneNode = handleNode.transform.parent
	
	local currentRotEuler = Euler(self.offset.curRot)
	local currentDeadzoneEuler = Euler(Vector3(self.offset.deadzone.x, self.offset.deadzone.y, 0))
	local currentSwayEuler = Euler(Vector3(-self.offset.sway.y, self.offset.sway.x, -self.offset.sway.x))

	local sprintEuler = Euler(self.offset.sprint.current.rot)
	local bobbingEuler = Euler(self.offset.bobbing.current.rot)
	local highLowReadyEuler = Euler(self.offset.high_low_ready.current.rot)

	local weaponUpwardsCollisionVector3 = Vector3(0, 0, 0)
	local weaponRightsCollisionVector3 = Vector3(0, 0, 0)

	local positionXWeaponCollision = 0
	local positionYWeaponCollision = 0
	local positionZWeaponCollision = pushback / 5 -- is not used anywhere so it's okay if we can already add values into it

	if self.settings.weapon_upwards_collision == 1 then
		upVecRot = Vector3(0, pushback * 130, 0)
		positionXWeaponCollision = -pushback
	elseif self.settings.weapon_upwards_collision == -1 then
		upVecRot = Vector3(0, -pushback * 130, 0)
		positionXWeaponCollision = -pushback
	end

	if self.settings.weapon_rights_collision == 1 then
		weaponRightsCollisionVector3 = Vector3(pushback * 130, 0, 0)
		positionYWeaponCollision = pushback * 2

	elseif self.settings.weapon_rights_collision == -1 then
		weaponRightsCollisionVector3 = Vector3(-pushback * 130, 0, 0)
		positionYWeaponCollision = -pushback / 2

	end

	if self.settings.weapon_rights_collision == 0
	and self.settings.weapon_upwards_collision == 0
	and self.settings.lower_upon_collision == true then
		positionYWeaponCollision = pushback / 5
	end

	local weaponCollisionPosition = Vector3(positionXWeaponCollision, positionYWeaponCollision, positionZWeaponCollision)
	local weaponCollisionUpEuler = Euler(weaponUpwardsCollisionVector3)
	local weaponCollisionRightEuler = Euler(weaponRightsCollisionVector3)
	
	local currentPosition = self.offset.curPos
	local sprintPosition = self.offset.sprint.current.pos
	local bobbingPosition = self.offset.bobbing.current.pos
	local highLowReadyPosition = self.offset.high_low_ready.current.pos
	
	local positionVectors = currentPosition + weaponCollisionPosition + sprintPosition + bobbingPosition + highLowReadyPosition
	local rotationEulers = currentRotEuler * sprintEuler * bobbingEuler * highLowReadyEuler * weaponCollisionUpEuler * weaponCollisionRightEuler
	
	local lerpPosition = Vector3.Lerp(handleNode.transform.localPosition, positionVectors, Time.deltaTime * 12)
	local lerpRotation = Quaternion.Slerp(handleNode.transform.localRotation, rotationEulers, Time.deltaTime * 12)
	
	local deadzoneLerpRot = Quaternion.Slerp(
		deadzoneNode.transform.localRotation,
		currentDeadzoneEuler * currentSwayEuler,
		Time.deltaTime * 12
	)

	deadzoneNode.transform.localRotation = deadzoneLerpRot
	handleNode.transform.localPosition = lerpPosition
	handleNode.transform.localRotation = lerpRotation

	if self.settings.allow_weapon_rotate == true then
		local weaponPositionVector = Vector3(self.offset.weapon_rotate.pos.x, self.offset.weapon_rotate.pos.y, 0)
		local weaponRotateEuler = Euler(Vector3(self.offset.weapon_rotate.rot.x, self.offset.weapon_rotate.rot.y, 0))

		local lerpRotateWeaponPosition = Vector3.Lerp(deadzoneNode.transform.parent.transform.localPosition, weaponPositionVector, Time.deltaTime * 12)
		local lerpRotateWeaponRotation = Quaternion.Slerp(deadzoneNode.transform.parent.transform.localRotation, weaponRotateEuler, Time.deltaTime * 12)

		deadzoneNode.transform.parent.transform.localPosition = lerpRotateWeaponPosition
		deadzoneNode.transform.parent.transform.localRotation = lerpRotateWeaponRotation
	end
end

-- restrictions for slow walking
function main_wfm:restrictWhenSlowWalk()
	-- true = we've failed to pass the check
	-- false = we've passed
	if tostring(self.character.stance) ~= "Stand" then
		return true
	end
	if self.character.isSprinting == true then
		return true
	end
	if self.character.isDead == true then
		return true
	end
	if self.character.isFallenOver == true then
		return true
	end
	if self.character.isSeated == true then
		return true
	end
	if self.character.isDead == true then
		return true
	end
	if self.character.isOnLadder == true then
		return true
	end
	-- i have no idea what the fuck this even means since it's not even explained in the documentation but just to be safe i'll keep it here for now
	if self.character.isInvulnerable == true then
		return true
	end
	return false -- ggfez
end

-- does checks whether player is in a wehhickle that could support the functions
function main_wfm:returnVehicleStatus()

	-- being seated doesn't always mean that this should be turned off
	if Player.actor.activeSeat then

		-- is a driver
		if Player.actor.isDriver == true then
			return true
		end

		-- counts as driving if we're on a machine gun of the vehicle
		if Player.actor.activeWeapon and Player.actor.activeWeapon.slot == -1 then
			return true
		end

		return false -- returning false since we're good to go despite being seated
	end
	
	return false -- returning false since we aren't even seated
end

-- seperating a names within a list with a ;
function main_wfm:parseWeaponString(weaponString)
    local weapons = {}
    for weaponName in weaponString:gmatch("[^;]+") do
		local matched = weaponName:match("^%s*(.-)%s*$")
		weapons[matched] = tostring(matched)
		print("_"..weapons[matched].."_")
    end
    return weapons
end

function lerp(a, b, t)
    return a + (b - a) * t
end