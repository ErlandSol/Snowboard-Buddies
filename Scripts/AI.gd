extends Node3D
class_name AI

@onready var player : Player = $".."

@export var max_speed = 350
@export var steer_force = 0.1
@export var look_ahead = 100
@export var num_rays = 8

@onready var player_influence: Area3D = $"../PlayerInfluence"

const arrowSize = 0.1
# context array
var ray_directions : Array[Vector3] = []
var interest = []
var danger = []

var chosen_dir = Vector3.ZERO
var velocity = Vector3.ZERO
var acceleration = Vector3.ZERO
var rot := Vector3.ZERO
var playersClose : Array[Player] = []

var innerTurnDesire := 0.0
var outerTurnDesire := 0.0
var carveDesire := 0.0

@onready var preferedDirection = 1

@export_flags_3d_physics var collisionMask

func _ready():
	
	randomize()
	preferedDirection = sign(randf_range(-1,1))
	interest.resize(num_rays)
	danger.resize(num_rays)
	ray_directions.resize(num_rays)
	for i in num_rays:
		var angle = i * 2 * PI / num_rays
		ray_directions[i] = Vector3.FORWARD.rotated(Vector3.UP,angle)
	DebugDraw3D.scoped_config().set_thickness(0.04).set_center_brightness(0.5)

func getPlayerInterest(rayDirection):
	var vector := Vector3.ZERO 
	
	for targetPlayer in playersClose:
		if targetPlayer.racePosition > player.racePosition:
			vector += Vector3.RIGHT 
		#else:
			#vector += Vector3.FORWARD
	return rayDirection.dot(vector)	

var sharpness := 0.0
func set_interest(delta):
	var path3d = Game.currentLevel.path3d
	#path3d = null
	if path3d:
		var target_global_pos: Vector3 = player.position + player.forwardDirection * 10
		var target_local_pos: Vector3 = path3d.to_local(target_global_pos)
		var target_position =  path3d.curve.get_closest_point(target_local_pos)
		var path_direction = (target_position-global_position).normalized()
		
		var offset = path3d.curve.get_closest_offset(target_local_pos)
		#print()
		
		var points = [
			path3d.curve.sample_baked(offset),
			path3d.curve.sample_baked(offset+5),
			path3d.curve.sample_baked(offset+10)
		]
		

		#DebugDraw3D.draw_arrow_ray(player.position,player.transform.basis.x,sharpness,Color.BLUE,arrowSize)	
		outerTurnDesire = min(1,abs(sharpness) * player.velocity.length() / 10)
		innerTurnDesire = 1 - outerTurnDesire

		var playerVector = Vector3.ZERO
		for p in playersClose:
			playerVector += p.position
			
		var playerDirection := Vector3.ZERO
		var playerCrossProduct := Vector3.ZERO
		var playerDot := 0.0
		var dir := Vector3.ZERO
		
		if not playersClose.is_empty():
			playerDirection = (playerVector - player.position).normalized()
			playerCrossProduct = playerDirection.cross(Vector3.UP) * preferedDirection
			playerDot = playerDirection.dot(player.sideDirection)
			dir = playerDot * -player.sideDirection
			
		DebugDraw3D.draw_arrow_ray(player.position,playerDirection,1,Color.PURPLE,arrowSize)	
		DebugDraw3D.draw_arrow_ray(player.position,dir,1,Color.YELLOW,arrowSize)	
		for i in num_rays:
			var path_dot = ray_directions[i].dot(path_direction)
			
			var gf = ray_directions[i].dot(dir)
			#var player_dot_right = ray_directions[i].dot(-player.sideDirection * (1 if preferedDirection == -1 else 0.6)) 
			#var player_dot_left = ray_directions[i].dot(player.sideDirection * (1 if preferedDirection == 1 else 0.6))
			
			#var leftDesire = player_dot_right * 
			interest[i] = max(0, path_dot )
			interest[i] += max(0,gf)
			
			#interest[i] += max(0, player_dot_left if (not playersClose.is_empty()) else 0)
			
			DebugDraw3D.draw_arrow_ray(player.position,ray_directions[i].rotated(Vector3.UP,rotation.y),interest[i],Color.GREEN,arrowSize)
	else:
		set_default_interest()


func get_curvature(points) -> float:

	var p1 = player.position
	var p2 = points[0]
	var p3 = points[2]
	var v1 = p2 - p1
	var v2 = p3 - p2
	#return v1.cross(v2).length() / (v1.length() * v2.length())
	var turn_normal = v1.cross(v2)
	var curvature = turn_normal.length() / (v1.length() * v2.length())
	var sign = sign(turn_normal.dot(Vector3.UP))
	return curvature * sign
	
func set_default_interest():
	# Default to moving forward
	for i in num_rays:
		var d = ray_directions[i].dot(player.transform.basis.z)
		interest[i] = max(0, d)






func set_danger():
	# Cast rays to find danger directions
	var space_state = get_world_3d().direct_space_state
	var offset = Vector3.UP * 1
	var length = 2
	for i in num_rays:
		
		var b = max(0,ray_directions[i].dot(player.transform.basis.z))
		var dirLength = length 
		var query = PhysicsRayQueryParameters3D.create(player.position + offset, player.position + offset + ray_directions[i] * dirLength,collisionMask)

		query.collide_with_areas = false
		query.collide_with_bodies = true
		query.hit_back_faces = true
		
		var result := space_state.intersect_ray(query)	
		var delta : Vector3 = global_position + offset - result.get("position") if result else Vector3.ZERO
		var distance := delta.length()

		var component1 = distance if result else 0.0

		danger[i] = component1
		
		#DebugDraw3D.draw_arrow_ray(player.position,ray_directions[i],dirLength,Color.NAVAJO_WHITE,arrowSize)
		DebugDraw3D.draw_arrow_ray(player.position + offset,ray_directions[i],danger[i],Color.RED,arrowSize)

func choose_direction():
	for i in num_rays:
		if danger[i] > 0.0:
			interest[i] = 0.0
			#interest[i] = max(0.0, interest[i]-danger[i])
	 # Choose direction based on remaining interest
	chosen_dir = Vector3.ZERO
	for i in num_rays:
		chosen_dir += ray_directions[i] * interest[i]
	chosen_dir = chosen_dir.normalized()	

func NPCInput(delta):
	
	set_interest(delta)
	set_danger()
	choose_direction()
	var y_rotation = atan2(chosen_dir.x, chosen_dir.z)
	player.rotation.y = lerp_angle(player.rotation.y, y_rotation, delta * 5)
	
	
	for p in playersClose:
		#print(p)
		DebugDraw3D.draw_arrow(player.position,p.position,Color.RED,arrowSize)
	
	if player.is_on_floor():
		if player.velocity.dot(player.forwardDirection) < 3:
			if randi_range(0,5) == 1:
				player.Jump()

func _on_player_influence_body_entered(body: Node3D) -> void:
	#print("HEY")
	if not body is Player: return
	if body == player: return
	if body in playersClose: return
	playersClose.append(body)


func _on_player_influence_body_exited(body: Node3D) -> void:
	if not body is Player: return
	if body == player: return
	if not body in playersClose: return
	playersClose.erase(body)
