extends "res://tools/plan4_play.gd"
## Как едут машины миссий: стоят, бьются о стены, переставляются. Робот-игрок проходит этап без окна, в конце строки «ПРОБА».
## SEED=1 godot --headless --path . -s tools/mission_drivers.gd -- chapter_one ambush ambush --long   (ещё: chase, police; race race race)
class Eye extends Node:
	var g; var st={}; var t:=0.0; var n:=0
	func _init(): process_physics_priority=50
	var failed=null
	func _physics_process(dt):
		if g.story and not g.story._attempt.is_empty() and g.story._attempt.result=='fail' and not is_same(failed,g.story._attempt):
			failed=g.story._attempt;print('ПРОБА провал: ',failed.reason)
		if g.game==null or g.story==null: return
		var a=g.story._attempt
		if a.is_empty() or a.closed or a.module==null or not ("_pilot" in a.module) or a.module._pilot==null: return
		if "_over" in a.module and a.module._over: return
		if "_won" in a.module and a.module._won: return
		if "_go" in a.module and not a.module._go: return
		var pilot=a.module._pilot
		for name_ in pilot.drivers:
			var d=pilot.drivers[name_]; var car=pilot.cars.get_car(name_)
			if car==null: continue
			var k=g.story.stage_id+"/"+name_
			if not st.has(k): st[k]={time=0.0,still=0.0,long=0,maxstill=0.0,cur=0.0,tp=0,tpseen=0,off=0.0,wall=0,rev=0.0,at=car.global_position,v=car.linear_velocity.length(),was=pilot.seen(car.global_position*3.571),path=0.0,far=0.0,near=0.0,spin=0.0,carhit=0}
			var s=st[k]; var p=car.global_position; var v=car.linear_velocity.length()
			if d.mode=="stop" or pilot.cars.broken(name_): s.at=p; s.v=v; s.cur=0.0; continue
			s.time+=dt
			var jump=p.distance_to(s.at)
			if jump>6.0:
				s.tp+=1
				if s.was or pilot.seen(p*3.571): s.tpseen+=1
			else: s.path+=jump
			var tx=pilot.cars.get_car("taxi")
			var go=tx!=null and tx.linear_velocity.length()>4.0
			var tn=pilot.graph.nearest_link(tx.global_position*3.571) if tx else {}
			var ton=not tn.is_empty() and tn.dist<=26
			if v<1.5 and s.cur>0.6 and s.cur-dt<=0.6 and go:
				var f={}
				for h in [0.35,0.9]:
					for x in [-0.8,0.0,0.8]:
						var fr=p+car.global_basis.x*x+Vector3.UP*(h-car.height)
						var q=PhysicsRayQueryParameters3D.create(fr,fr-car.global_basis.z*(car.half.z+2.0),255);q.exclude=[car.get_rid()]
						var hit=car.get_world_3d().direct_space_state.intersect_ray(q)
						if not hit.is_empty(): f[str(hit.collider.get_parent().name)+":"+str(hit.collider.collision_layer)]=1
				print("ПРИЧИНА ",k," до такси ",int(tx.global_position.distance_to(p))," впереди ",f.keys()," назад ",snapped(d.stuck.back,.1)," мели ",d.stuck.jams," режим ",d.get("sees","")," цель держать ",d.keep," y ",snapped(car.global_basis.y.y,.01)," поз ",Vector2i(int(p.x),int(p.z)))
			if v<1.5 and go: s.still+=dt; s.cur+=dt; s.maxstill=maxf(s.maxstill,s.cur)
			else:
				if s.cur>1.5: s.long+=1
				s.cur=0.0
			if car.speed<-0.8: s.rev+=dt
			if s.v-v>4.0 and jump<6.0:
				var solid=false
				for i in 16:
					var dir=Vector3.FORWARD.rotated(Vector3.UP,TAU*i/16)
					var q=PhysicsRayQueryParameters3D.create(p+Vector3.UP*(0.6-car.height),p+Vector3.UP*(0.6-car.height)+dir*(car.half.z+0.7),17)
					if not car.get_world_3d().direct_space_state.intersect_ray(q).is_empty(): solid=true
				if solid: s.wall+=1
				else: s.carhit+=1
			var near=pilot.graph.nearest_link(p*3.571)
			if ton and (near.is_empty() or near.dist>26): s.off+=dt
			var taxi=pilot.cars.get_car("taxi")
			if taxi:
				var q=taxi.global_position.distance_to(p)
				if q>120: s.far+=dt
				if q<25: s.near+=dt
			s.at=p; s.v=v
			n+=1
			if n%10==0: s.was=pilot.seen(p*3.571)
	var once:=0.0
	func _process(dt):
		if OS.get_environment("WHAT")=="" or g.game==null: return
		once+=dt
		if once<3.0: return
		once=0.0
		var car=g.game.sys("enter").car_of_player()
		if car==null or car.linear_velocity.length()>1.5: return
		for h in [0.2,0.5,0.9]:
			for x in [-0.7,0.0,0.7]:
				var from=car.global_position+car.global_basis.x*x+Vector3.UP*(h-car.height)
				var q=PhysicsRayQueryParameters3D.create(from,from-car.global_basis.z*6.0,255)
				q.exclude=[car.get_rid()]
				var hit=car.get_world_3d().direct_space_state.intersect_ray(q)
				if not hit.is_empty(): print("ЧТО высота ",h," ",hit.collider.get_path()," слой ",hit.collider.collision_layer," м ",snapped(from.distance_to(hit.position),.1)," ",hit.position)
	func _exit_tree(): report()
	func report():
		for k in st:
			var s=st[k]
			print("ПРОБА %s: %d с | средняя %d км/ч | стоит %.1f с (раз дольше 1,5 с: %d, самое долгое %.1f) | назад %.1f с | вне дороги %.1f с | о стены %d, о машины %d | перестановок %d, на виду %d | рядом <25 м %d%% | дальше 120 м %d%%"%[k,s.time,s.path/maxf(s.time,.1)*3.6,s.still,s.long,s.maxstill,s.rev,s.off,s.wall,s.carhit,s.tp,s.tpseen,100*s.near/maxf(s.time,.1),100*s.far/maxf(s.time,.1)])
var eye
func _initialize():
	seed(int(OS.get_environment("SEED")))
	eye=Eye.new();eye.g=self;root.add_child(eye)
	super._initialize()

