extends Node3D
const Art = preload("res://art.gd")

func solid(p: Vector3, size: Vector3, color: String, angle: float = 0) -> void:
	var body := StaticBody3D.new()
	body.position = p
	body.rotation.x = angle
	add_child(body)
	if not color.is_empty():
		Art.part(body,Vector3.ZERO,size,color,"box")
	var hit := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	hit.shape = box
	body.add_child(hit)

func _ready() -> void:
	Art.light(self)
	Art.part(self,Vector3(0,-0.56,0),Vector3(600,0.2,600),"25bbc9","box")
	Art.part(self,Vector3(0,-0.31,0),Vector3(56,0.56,56),"ffe1a2","disc")
	Art.part(self,Vector3(0,-0.16,0),Vector3(48,0.32,48),"83c963","disc")
	solid(Vector3(0,-0.5,0),Vector3(56,1,56),"")
	Art.part(self,Vector3.ZERO,Vector3(8,0.04,8),"efd18d","disc")
	Art.part(self,Vector3(0,0,8),Vector3(2.6,0.018,30),"edd194","box")
	Art.part(self,Vector3.ZERO,Vector3(29,0.022,2.6),"edd194","box")
	# Inclined boardwalk rising two metres over eight metres.
	solid(Vector3(0,0.85,-11),Vector3(4,0.3,sqrt(68)),"c28a51",atan(0.25))
	solid(Vector3(0,1,-17),Vector3(6,2,4),"eeb479")
	for i in range(10):
		var p := Vector3(0,0.1+i*0.2,-7.4-i*0.8)
		Art.part(self,p,Vector3(4.1,0.03,0.76),"f1bc79" if i%2 else "e4a769","box").rotation.x = atan(0.25)
	for side in [-1,1]:
		for i in range(4):
			var x: float = side * (4+i*3)
			tree(Vector3(x,0,-4 if i == 0 else -13-i*1.2))
			tree(Vector3(-x,0,7+i*2))
		house(Vector3(side*6.4,0,-10),"dc614a" if side < 0 else "288c92")
		house(Vector3(side*13,0,3),"ef9753")
		for i in range(16):
			var p := Vector3(side*(2.4+abs(sin(i)*3)),0.1,-5-i*0.43)
			Art.part(self,p,Vector3(0.1,0.3,0.1),"469c55","disc")
			Art.part(self,p+Vector3.UP*0.2,Vector3.ONE*0.23,["fff5cf","ff8581","ffc83f"][i%3])
	for i in range(12):
		var p := Vector3(sin(i*0.524)*64,5+i%3*2,cos(i*0.524)*64)
		for j in range(3):
			Art.part(self,p+Vector3(j*3,2 if j==1 else 0,0),Vector3(8,5,7),"fffdfa")

func tree(p: Vector3) -> void:
	solid(p+Vector3.UP*1.25,Vector3(0.62,2.5,0.62),"884e34")
	solid(p+Vector3.UP*3.25,Vector3(2.4,1.6,2.4),"")
	Art.part(self,p+Vector3.UP*3.2,Vector3(3.1,3,3.1),"288962")
	Art.part(self,p+Vector3(0.42,4,0.2),Vector3(2.35,2.4,2.35),"56b955")
	for i in range(3):
		Art.part(self,p+Vector3(i-1,3.3+sin(i*4)*0.55,1.2),Vector3.ONE*0.36,"ff933d")

func house(p: Vector3, roof: String) -> void:
	solid(p+Vector3.UP*1.6,Vector3(5,3.2,4),"ffe4b0")
	Art.part(self,p+Vector3.UP*3.1,Vector3(5.8,0.32,4.8),roof,"box")
	Art.part(self,p+Vector3.UP*4.2,Vector3(8.0,2.4,6.6),roof,"cone").rotation.y = PI/12
	Art.part(self,p+Vector3(0,1,2),Vector3(1.35,2,0.14),"965232","box")
	for x in [-1.6,1.6]:
		Art.part(self,p+Vector3(x,1.7,2),Vector3(1.2,1.1,0.2),"fff7ec","box")
		Art.part(self,p+Vector3(x,1.7,2.1),Vector3(1,0.9,0.1),"488a94","box")
