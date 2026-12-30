extends RefCounted
## Original render meshes. Created once per kind, never in the placement,
## collision or physics loops. Clockwise faces for Godot; color is authored sRGB.
class Draft:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	func tri(a:Vector3,b:Vector3,c:Vector3,color:Color,out:Vector3) -> void:
		var n := (c-a).cross(b-a)
		if n.length_squared()<1e-12: return
		if n.dot(out)<0.0:
			var tmp:=b;b=c;c=tmp;n=-n
		n=n.normalized()
		for q in [a,b,c]:
			points.append(q); normals.append(n); colours.append(color)
	func smooth_face(a:Vector3,b:Vector3,c:Vector3,ca:Color,cb:Color,cc:Color)->void:
		var n:=(c-a).cross(b-a)
		if n.length_squared()<1e-12:return
		if n.y<0:
			var tmp:=b;b=c;c=tmp;var ct:=cb;cb=cc;cc=ct;n=-n
		n=n.normalized()
		for q in [a,b,c]:points.append(q);normals.append(n)
		colours.append(ca);colours.append(cb);colours.append(cc)
	func finish() -> ArrayMesh:
		var arr := []; arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX]=points; arr[Mesh.ARRAY_NORMAL]=normals; arr[Mesh.ARRAY_COLOR]=colours
		var m:=ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
		return m

static var cache := {}

static func _form(d:Draft,offset:Vector3,level:PackedFloat32Array,radii:PackedFloat32Array,
		sx:float,sz:float,count:int,seed_value:float,stone:Color,breakage:float=0.16)->void:
	var rings:Array[PackedVector3Array]=[]
	for j in level.size():
		var ring:=PackedVector3Array()
		for k in count:
			var a:=float(k)/count*TAU
			var edge:=0.90+0.07*sin(3.0*a+seed_value)+0.03*cos(7.0*a+0.4*seed_value+j)
			var nick:=maxf(0.0,sin(a*2.0+seed_value))*breakage if j==level.size()-1 else 0.0
			ring.append(offset+Vector3(sx*(cos(a)*radii[j]*edge + .05*sin(float(j)+seed_value)),
				level[j]-nick,sz*(sin(a)*radii[j]*edge + .04*cos(float(j)+seed_value))))
		rings.append(ring)
	for j in rings.size()-1:
		for k in count:
			var k2:=(k+1)%count
			var a:Vector3=rings[j][k];var b:Vector3=rings[j][k2]
			var c:Vector3=rings[j+1][k2];var e:Vector3=rings[j+1][k]
			var outward:=a+b-offset*2.;outward.y=0.
			var clr:=stone.darkened(.14-.11*float(j)/float(rings.size())+.045*sin(float(k)*2.1+seed_value))
			d.tri(a,b,c,clr,outward);d.tri(c,e,a,clr,outward)
	var cap:Vector3=offset+Vector3.UP*(level[-1]-.35*breakage)
	for k in count:d.tri(rings[-1][k],rings[-1][(k+1)%count],cap,stone,Vector3.UP)

## Curved, staggered fans leave sky between whorls. No cards, alpha sorting
## or extra surfaces. The lowest solid remains the original .32 m trunk.
static func _whorl(d:Draft,h:float,reach:float,phase:float,n:int,ink:Color)->void:
	for k in n:
		var a:=float(k)*TAU/n+phase
		var dir:=Vector3(cos(a),0,sin(a));var side:=Vector3(-dir.z,0,dir.x)
		var jitter:=sin(k*5.13+phase*2.36)
		var r:=reach*(.9+.09*jitter)
		var base:=Vector3(.04*sin(h),h,.04*cos(h))
		var tail:=base+dir*r+side*.075*r*jitter-Vector3.UP*.48*r
		var l:=base+dir*(r*.54)+side*(r*.34)-Vector3.UP*.30*r
		var right:=base+dir*r*.51-side*r*.28-Vector3.UP*.35*r
		var seam:=base+dir*r*.54-Vector3.UP*.16*r
		var fork:=base+dir*.85*r+side*.19*r-Vector3.UP*.45*r
		var clr:=ink.darkened(.08+.06*jitter)
		d.tri(base,l,seam,clr,Vector3.UP);d.tri(base,seam,right,clr.lightened(.018),Vector3.UP)
		d.tri(l,fork,seam,clr,Vector3.UP);d.tri(fork,tail,seam,clr,Vector3.UP)
		d.tri(seam,tail,right,clr.lightened(.012),Vector3.UP)
		# Folded lower surface catches grazing light from beneath without double-sided overdraw.
		d.tri(l,base,right,clr.darkened(.22),Vector3.DOWN)
		d.tri(l,right,tail,clr.darkened(.19),Vector3.DOWN)

static func pine(edge:bool,ancient:bool)->ArrayMesh:
	var id:="pine_%s_%s"%[edge,ancient]
	if cache.has(id):return cache[id]
	var d:=Draft.new()
	var bark:=Color("494036")
	var needles:=Color("294b3b") if not edge else Color("1d322d")
	_form(d,Vector3.ZERO,[0,.14,1.35,3.55,5.08],[1,.77,.57,.34,.06],.28,.27,7,3.1,bark,.025)
	# Root flares confined to the original trunk cylinder.
	for k in 5:
		var a:=TAU*k/5.;var u:=Vector3(cos(a),0,sin(a));var s:=Vector3(-u.z,0,u.x)
		d.tri(u*.16+Vector3.UP*(.33+.06*sin(a)),u*.31+s*.025,u*.20-s*.062,bark.darkened(.17),u)
	var tiers:=5 if edge else 7
	for i in tiers:
		var t:=float(i)/(tiers-1)
		var h:=lerpf(2.16,4.96,t)
		var r:=lerpf(1.33,.16,t)
		_whorl(d,h,r,float(i)*2.37+(.55 if ancient else -.24),5 if edge else 6,needles.lerp(Color("445e4b"),t*.5))
	if not edge:
		_fern(d,Vector3(.37,.012,.09),.32,.2,Color("526548"))
		_fern(d,Vector3(.51,.012,-.15),.19,.8,Color("59694e"))
	cache[id]=d.finish();return cache[id]

static func rock()->ArrayMesh:
	if cache.has("basalt"):return cache.basalt
	var d:=Draft.new()
	# Multiple exposed beds, all surface projection confined to the .7 m collision.
	_form(d,Vector3(-.12,0,-.015),[-.04,.13,.31,.52],[1.,1,.86,.54],.50,.52,8,2.4,Color("586263"),.13)
	_form(d,Vector3(.29,0,.16),[-.02,.08,.19,.28],[1.,.98,.81,.45],.31,.27,7,3.7,Color("68715c"),.05)
	_form(d,Vector3(-.29,0,.25),[-.01,.07,.15],[1.,.88,.62],.22,.19,7,1.4,Color("535e4d"),.035)
	cache.basalt=d.finish();return cache.basalt

static func marker()->ArrayMesh:
	if cache.has("marker"):return cache.marker
	var d:=Draft.new()
	_form(d,Vector3.ZERO,[0,.09,.19,.64,.93,1.03],[1,.96,.78,.85,.67,.40],.40,.17,10,2.45,Color("716e73"),.075)
	# A slipped front slab, not random pebbles: its matching stone fragments
	# occupy the old .85 m plot; outside its solid they never exceed .12 m.
	_form(d,Vector3(.08,-.018,-.38),[-.02,.054,.129],[1.,.96,.78],.29,.17,7,.45,Color("918e84"),.031)
	_form(d,Vector3(.34,-.01,-.28),[-.01,.040,.082],[1.,.83,.56],.13,.105,6,1.3,Color("797a70"),.018)
	_rushes(d,Vector3(-.35,0,-.20),.77,.8,true)
	_rushes(d,Vector3(-.43,0,-.28),.49,1.6,true)
	_limb(d,[Vector3(-.24,.018,-.45),Vector3(-.36,.065,-.30),Vector3(-.42,.16,-.28),Vector3(-.48,.20,-.25)],[.024,.018,.014,.006],Color("857b63"),.3,4)
	cache.marker=d.finish();return cache.marker

static func column()->ArrayMesh:
	if cache.has("column"):return cache.column
	var d:=Draft.new()
	_form(d,Vector3.ZERO,[0,.17,.23,.33,1.0,1.08,1.17,2.43,2.51,2.58,2.98,3.19],[1,.97,.72,.76,.66,.68,.65,.59,.63,.61,.65,.77],.51,.50,12,.2,Color("776955"),.18)
	cache.column=d.finish();return cache.column

# Beyond the physical wall only. A 3m guard covers the largest projected grid
# triangle (sqrt(2)*1.6m), so all traversable triangles stay perfectly horizontal.
static func exterior_height(p:Vector2,radius:float)->float:
	var t:=p.length()-radius
	if t<=3.0:return 0.
	var a:=p.angle()
	var ridge:=2.1+1.6*sin(a*7.+.9)+.85*sin(a*15.-.8)+.53*cos(a*23.+t*.08)
	return smoothstep(3.,16.,t)*maxf(.4,2.0+ridge+.6*sin(t*.4+a*9.))

## The arena keeps its original number, centres, random stream and crown envelope.
## Normalised to the same Transform3D as the artist's old primitives.
static func arena_boughs()->ArrayMesh:
	if cache.has("arena_bough"):return cache.arena_bough
	var d:=Draft.new()
	_whorl(d,.01,.98,.17,6,Color("284334"))
	_whorl(d,.22,.59,2.52,5,Color("324e3a"))
	_whorl(d,.45,.24,.63,4,Color("3b5440"))
	cache.arena_bough=d.finish();return cache.arena_bough

static func standing_stone()->ArrayMesh:
	if cache.has("standing_stone"):return cache.standing_stone
	var d:=Draft.new()
	_form(d,Vector3.ZERO,[-.5,-.35,.03,.35,.50],[.93,1,.92,.79,.55],.5,.5,8,2.9,Color("59605c"),.105)
	cache.standing_stone=d.finish();return cache.standing_stone

## Rough tapered, jointed limb. The foot stays slim where collision matters.
static func _limb(d:Draft,nodes:Array,radii:Array,tint:Color,phase:float,n:=6)->void:
	var rings:Array[PackedVector3Array]=[]
	for j in nodes.size():
		var axis:Vector3=(nodes[mini(j+1,nodes.size()-1)]-nodes[maxi(0,j-1)]).normalized()
		var u:Vector3=axis.cross(Vector3.FORWARD).normalized()
		var v:Vector3=axis.cross(u).normalized()
		var ring:=PackedVector3Array()
		for k in n:
			var a:=TAU*k/n+phase
			ring.append(nodes[j]+(u*cos(a)+v*sin(a))*float(radii[j])*(.92+.08*cos(3.*a+phase)))
		rings.append(ring)
	for j in rings.size()-1:
		for k in n:
			var h:=(k+1)%n;var p0:Vector3=rings[j][k];var p1:Vector3=rings[j][h]
			var p2:Vector3=rings[j+1][h];var p3:Vector3=rings[j+1][k];var off:Vector3=(p0+p1)*.5-nodes[j]
			var col:=tint.darkened(.04+.09*sin(float(k)+phase)*sin(float(k)+phase))
			d.tri(p0,p1,p2,col,off);d.tri(p2,p3,p0,col,off)
	for k in n:d.tri(rings[-1][k],rings[-1][(k+1)%n],nodes[-1],tint.lightened(.025),nodes[-1]-nodes[-2])

static func snag()->ArrayMesh:
	if cache.has("snag"):return cache.snag
	var d:=Draft.new();var bark:=Color("594e44")
	_limb(d,[Vector3.ZERO,Vector3(.04,.44,0),Vector3(-.12,1.3,-.03),Vector3(.08,2.1,-.04),Vector3(-.11,2.65,.03),Vector3(.08,3.04,.02)],[.28,.21,.17,.13,.085,.025],bark,1.2,8)
	_limb(d,[Vector3(.02,1.92,-.04),Vector3(.41,2.25,.04),Vector3(.74,2.30,.16),Vector3(.93,2.64,.24)],[.135,.083,.045,.008],bark,.73)
	_limb(d,[Vector3(.47,2.26,.08),Vector3(.57,2.46,.01),Vector3(.62,2.59,-.09)],[.05,.029,.006],bark,1.4)
	_limb(d,[Vector3(-.11,1.24,0),Vector3(-.40,1.66,.08),Vector3(-.62,1.77,.16),Vector3(-.76,2.09,.14)],[.13,.073,.035,.01],bark,.4)
	_limb(d,[Vector3(-.08,2.5,0),Vector3(-.27,2.63,-.12),Vector3(-.32,2.82,-.21)],[.062,.037,.006],bark.darkened(.07),2.)
	# Roots run no farther than the old .3 m low trunk footprint.
	for i in 4:
		var a:=i*1.62+.51;var u:=Vector3(cos(a),0,sin(a))
		_limb(d,[u*.12+Vector3.UP*.24,u*.22+Vector3.UP*.08,u*.278+Vector3.UP*.024],[.073,.043,.012],bark.darkened(.12),a,4)
	cache.snag=d.finish();return cache.snag

## Bracket fungi attach from one side to a drowned, splintered stump.
## Scalloped outer ridges and a darker underside replace the toy umbrella.
static func bog_fungus(spores:bool)->ArrayMesh:
	var id:="bog_%s"%spores
	if cache.has(id):return cache[id]
	var d:=Draft.new();var wood:=Color("514d3e")
	if not spores:
		_limb(d,[Vector3.ZERO,Vector3(.06,.3,.04),Vector3(-.075,.94,.06),Vector3(.01,1.52,-.08),Vector3(-.11,2.00,-.12),Vector3(-.26,2.24,-.115)],[.38,.26,.23,.19,.12,.021],wood,.2,9)
		_limb(d,[Vector3(-.04,1.30,0),Vector3(.17,1.68,.04),Vector3(.21,1.96,.14)],[.16,.093,.028],wood.darkened(.05),1.2)
	if not spores:
		_rushes(d,Vector3(.61,.005,-.12),1.0,.9,false)
		_rushes(d,Vector3(.73,.01,.08),.77,1.3,false)
		_rushes(d,Vector3(-.44,.008,.38),.92,2.3,false)
		_rushes(d,Vector3(-.58,.008,.47),.70,2.8,false)
		_limb(d,[Vector3(.12,.27,.02),Vector3(.23,.17,.12),Vector3(.46,.058,.19),Vector3(.70,.022,.21)],[.083,.076,.058,.018],wood.darkened(.13),.44,6)
	for j in 7:
		var a:=float(j)*2.19+.45;var reach:float=[.34,.57,.45,.93,.75,.49,.30][j]
		var y:float=[.48,.78,1.01,1.27,1.58,1.81,1.99][j]
		var u:=Vector3(cos(a),0,sin(a));var v:=Vector3(-u.z,0,u.x)
		var pin:=Vector3(-.02,y,-.015)
		for k in 10:
			var g0:=(float(k)/10.-.5)*2.48;var g1:=(float(k+1)/10.-.5)*2.48
			var h0:=(.08*sin(4.0*g0+a)+.91)*reach;var h1:=(.08*sin(4.0*g1+a)+.91)*reach
			var e0:=pin+(u*cos(g0)+v*sin(g0))*(h0*(1.-.24*g0*g0))+Vector3.UP*(.023*sin(g0*4.)-.07*reach)
			var e1:=pin+(u*cos(g1)+v*sin(g1))*(h1*(1.-.24*g1*g1))+Vector3.UP*(.023*sin(g1*4.)-.07*reach)
			var m0:=pin.lerp(e0,.72)+Vector3.UP*.11*reach;var m1:=pin.lerp(e1,.72)+Vector3.UP*.11*reach
			var rusty:=Color("776656").lerp(Color("877163"),.5+.25*sin(a))
			if not spores:
				d.tri(pin,m0,m1,rusty.darkened(.18),Vector3.UP)
				d.tri(m0,e0,m1,rusty,Vector3.UP);d.tri(m1,e0,e1,rusty,Vector3.UP)
				d.tri(pin-Vector3.UP*.085,e1-Vector3.UP*.033,e0-Vector3.UP*.033,Color("534b3e"),Vector3.DOWN)
			else:
				d.tri(e0,e1,e1-Vector3.UP*.033,Color("9b8a6e"),u);d.tri(e1-Vector3.UP*.033,e0-Vector3.UP*.033,e0,Color("9b8a6e"),u)
	cache[id]=d.finish();return cache[id]

## Irregular saturated hollows. The outer strip has per-vertex coverage, so
## the ground shows through the ragged peat shelf (one opaque draw, no alpha
## sorting or coincident planes). No mechanically raised bank in walkable space.
static func peat_pool()->ArrayMesh:
	if cache.has("peat_pool"):return cache.peat_pool
	var d:=Draft.new();var rings:Array[PackedVector3Array]=[]
	var cols:Array[PackedColorArray]=[]
	const N:=54
	for j in 4:
		var ring:=PackedVector3Array();var colors:=PackedColorArray()
		for i in N:
			var a:=TAU*i/N
			var r:=.98+.15*sin(3.*a+.4)+.09*cos(5.*a-.3)+.04*sin(8.*a)+.022*cos(13.*a+1.4)
			var stretch:=1.-.14*maxf(0.,cos(2.*a+.5))
			var factor:float=[.66,.86,1.,1.16][j]
			ring.append(Vector3(cos(a)*r*factor*1.03,[.026,.026,.023,.019][j],sin(a)*r*factor*stretch))
			var col:Color=[Color("233734"),Color("273b37"),Color("313f35"),Color("343f34")][j]
			col.a=float([1.,1.,.57,0.][j]);colors.append(col)
		rings.append(ring);cols.append(colors)
	for i in N:
		var k:=(i+1)%N
		d.smooth_face(Vector3(0,.026,0),rings[0][i],rings[0][k],Color("253936"),cols[0][i],cols[0][k])
		for j in 3:
			d.smooth_face(rings[j][i],rings[j+1][i],rings[j+1][k],cols[j][i],cols[j+1][i],cols[j+1][k])
			d.smooth_face(rings[j+1][k],rings[j][k],rings[j][i],cols[j+1][k],cols[j][k],cols[j][i])
	cache.peat_pool=d.finish();return cache.peat_pool

## The burial house is a stone barrel-vault, not a box with a pyramid on top.
## Registered four-corner footprint, candle locations and doorway stay put.
static func ossuary()->ArrayMesh:
	if cache.has("ossuary"):return cache.ossuary
	var d:=Draft.new();var old:=Color("565852");var mortar:=Color("414747")
	_form(d,Vector3(0,0,-.13),[-.03,.22,1.42,1.53],[1.,1.,.93,.89],1.68,1.42,12,1.5,mortar,.03)
	# Rib vault runs front to back; uneven stones give the crown a stepped silhouette.
	for z in [-1.12,-.50,.12,.74,1.31]:
		_arch_ring(d,Vector3(0,1.26,z),1.54,1.14,.42,.26,old.darkened(.055*cos(z*2.7)),13)
	# Dark recess inside the portal; existing twin votive lights remain separate.
	var black:=Color("232728");var sill:=Vector3(0,.07,1.335)
	d.tri(sill+Vector3(-.63,0,0),sill+Vector3(.63,0,0),sill+Vector3(.63,1.24,0),black,Vector3.BACK)
	d.tri(sill+Vector3(.63,1.24,0),sill+Vector3(-.63,1.24,0),sill+Vector3(-.63,0,0),black,Vector3.BACK)
	for side in [-1.,1.]:
		_form(d,Vector3(side*.74,0,1.34),[0,.13,.52,.57,.90,1.24],[1.,1.,.84,.93,.82,.85],.28,.16,7,side,Color("73736a"),.025)
	_arch_ring(d,Vector3(0,1.17,1.40),.78,.65,.16,.12,Color("74746c"),9)
	cache.ossuary=d.finish();return cache.ossuary

## An arch is built in compression: voussoirs follow a curve, rather than a flat timber beam.
static func _arch_ring(d:Draft,offset:Vector3,rx:float,ry:float,thick:float,depth:float,col:Color,n:int)->void:
	for i in n:
		var a:=PI*float(i)/n+.006;var b:=PI*float(i+1)/n-.006
		var stone:=col.darkened(.04+.07*sin(i*2.16)*sin(i*2.16))
		var p:Array[Vector3]=[]
		for z in [-depth,depth]:
			for pair in [[a,0.],[b,0.],[b,thick],[a,thick]]:
				var angle:float=pair[0];var out:float=pair[1]
				p.append(offset+Vector3(cos(angle)*(rx+out),sin(angle)*(ry+out),z))
		var mid:=Vector3(cos((a+b)*.5),sin((a+b)*.5),0)
		var faces:=[[0,1,2,3,Vector3.FORWARD],[4,5,6,7,Vector3.BACK],[3,2,6,7,mid],[0,1,5,4,-mid],[0,3,7,4,Vector3(-mid.y,mid.x,0)],[1,2,6,5,Vector3(mid.y,-mid.x,0)]]
		for f in faces:
			d.tri(p[f[0]],p[f[1]],p[f[2]],stone,f[4]);d.tri(p[f[2]],p[f[3]],p[f[0]],stone,f[4])

static func pilgrim_gate()->ArrayMesh:
	if cache.has("pilgrim_gate"):return cache.pilgrim_gate
	var d:=Draft.new()
	for side in [-1.,1.]:
		var place:=Vector3(1.6*side,0,0)
		_form(d,place,[0,.20,.27,.54,.60,1.29,1.35,2.15,2.22,2.49],[1.,.99,.84,.83,.76,.72,.75,.67,.91,.94],.51,.49,9,side,Color("776f60"),.045)
	_arch_ring(d,Vector3(0,2.39,0),1.38,1.24,.42,.41,Color("8a7b65"),11)
	cache.pilgrim_gate=d.finish();return cache.pilgrim_gate

static var arena_soil_cache:Dictionary={}
static func arena_soil(source:Color,grain:Texture2D)->StandardMaterial3D:
	# Bounded palette (nine original tone bins); shared across scenes and seeds.
	var weight:=clampf((source.g-.095)/.09,0.,1.)
	var key:=clampi(roundi(weight*8.),0,8)
	if arena_soil_cache.has(key):return arena_soil_cache[key]
	var m:=StandardMaterial3D.new()
	m.albedo_color=Color("393a36").lerp(Color("45463e"),float(key)/8.)
	m.albedo_texture=grain;m.uv1_triplanar=true;m.uv1_world_triplanar=true
	m.uv1_scale=Vector3.ONE/8.;m.roughness=.97;m.metallic_specular=.11
	arena_soil_cache[key]=m;return m

## Sample the *rendered* triangle, rather than the analytical height between
## grid vertices. Keeps inaccessible trees planted on the exterior bank.
static func exterior_support(p:Vector2,radius:float)->float:
	const STEP:=1.6
	var extent:=radius+26.
	var grid:=(p+Vector2.ONE*extent)/STEP
	var cell:=grid.floor()
	var f:=grid-cell
	var a:=cell*STEP-Vector2.ONE*extent
	var b:=a+Vector2(STEP,0);var c:=a+Vector2(0,STEP)
	var by:=exterior_height(b,radius);var cy:=exterior_height(c,radius)
	if f.x+f.y<=1.:return (1.-f.x-f.y)*exterior_height(a,radius)+f.x*by+f.y*cy
	return (1.-f.y)*by+(1.-f.x)*cy+(f.x+f.y-1.)*exterior_height(a+Vector2.ONE*STEP,radius)

## Small clusters belong to an existing plant, marker or fallen column;
## no extra placement pass and no per-frame animation. Sparse negative space
## between them is deliberate. Heights are below low cover / combat warnings.
static func _fern(d:Draft,at:Vector3,reach:float,heading:float,foliage:Color)->void:
	for arm in 4:
		var a:=heading+float(arm)*1.57+.12*sin(arm)
		var u:=Vector3(cos(a),0,sin(a));var v:=Vector3(-u.z,0,u.x)
		var r:=reach*(.88+.12*cos(a*3.))
		var tail:=at+u*r+Vector3.UP*.13*r
		var knee:=at+u*.42*r+Vector3.UP*.37*r
		d.tri(at-v*.028*r,knee+v*.025*r,tail,foliage.darkened(.13),Vector3.UP)
		for j in 3:
			var t:=.23+j*.20;var stem:=at+u*(t*r)+Vector3.UP*r*(.18+.13*sin(t*PI))
			for signum in [-1.,1.]:
				var side:=v*float(signum);var l:=r*(.40-.26*t)
				var tip:=stem+side*l+u*l*.69-Vector3.UP*.08*l
				d.tri(stem,stem+side*l*.54+u*l*.54,tip,foliage,Vector3.UP)
				d.tri(stem,tip,stem+side*l*.56+u*l*.25,foliage.darkened(.12),Vector3.UP)

static func _rushes(d:Draft,at:Vector3,scale:float,phase:float,dry:bool)->void:
	var leaf:=Color("5a5544") if dry else Color("506145")
	for i in 7:
		var a:=phase+i*2.39;var u:=Vector3(cos(a),0,sin(a));var v:=Vector3(-u.z,0,u.x)
		var b:=at+u*scale*(.065+.03*sin(a))
		var mid:=b+u*.058*scale+Vector3.UP*scale*(.18+.045*cos(a))
		var tip:=b+u*scale*(.09+.085*cos(a*2.))+Vector3.UP*scale*(.22+.12*sin(a*.8))
		var half_width:=(.019 if dry else .032)*scale
		var colour:=leaf.darkened(.13+.09*sin(a))
		d.tri(b-v*half_width,mid-v*half_width,mid+v*half_width,colour,-u)
		d.tri(b-v*half_width,mid+v*half_width,b+v*half_width,colour,-u)
		d.tri(mid-v*half_width,tip,mid+v*half_width,colour.lightened(.025),-u)
		if i in [0,4] and not dry:
			var end:=tip+Vector3.UP*.09*scale
			_limb(d,[tip,end],[.014*scale,.011*scale],Color("71654d"),a,4)

static func forest_windthrow()->ArrayMesh:
	if cache.has("fallen_log"):return cache.fallen_log
	var d:=Draft.new()
	var bark:=Color("53483b")
	_limb(d,[Vector3(-1.26,.24,-.05),Vector3(-.69,.29,.02),Vector3(.06,.24,.055),Vector3(.84,.24,-.01),Vector3(1.22,.25,.02)],[.21,.28,.25,.24,.22],bark,.45,9)
	_limb(d,[Vector3(-.29,.35,.04),Vector3(-.42,.51,.22),Vector3(-.56,.54,.32)],[.13,.081,.017],bark.darkened(.1),1.2,6)
	_limb(d,[Vector3(.56,.23,-.03),Vector3(.74,.26,-.26),Vector3(1.,.12,-.36)],[.10,.07,.015],bark.darkened(.09),.2,6)
	# Broken end splinters and heartwood are muted, never pickup-yellow.
	for i in 4:
		var a:=TAU*i/4.+.55;var q:=Vector3(1.20,.25+cos(a)*.12,.02+sin(a)*.12)
		_limb(d,[q,q+Vector3(.11+.06*sin(a),.035*cos(a),.025*sin(a))],[.063,.008],Color("81735a"),a,5)
	# Long missing bark strip; exposed wood and moss mark the upper windward face.
	for j in 4:
		var x:float=-.88+j*.39
		var b0:=Vector3(x,.48+.013*cos(j*2.),.03)
		var b1:=Vector3(x+.38,.475+.014*sin(j),.025)
		d.tri(b0-Vector3(0,.01,.067),b1,b0+Vector3(.06,.01,.028),Color("8b7b62"),Vector3.UP)
		d.tri(b0+Vector3(.03,0,.041),b1+Vector3(0,-.01,.066),b1,Color("676b4b"),Vector3.UP)
	_fern(d,Vector3(-.54,.02,.38),.43,.6,Color("6d7a50"))
	_fern(d,Vector3(-.82,.017,.32),.30,1.4,Color("677749"))
	_fern(d,Vector3(.38,.022,-.36),.36,2.4,Color("697850"))
	cache.fallen_log=d.finish();return cache.fallen_log

static func rush_patch(dry:bool)->ArrayMesh:
	var id:="rush_%s"%dry
	if cache.has(id):return cache[id]
	var d:=Draft.new()
	_rushes(d,Vector3.ZERO,.45 if dry else .84,1.3,dry)
	if not dry:_rushes(d,Vector3(.12,0,-.055),.66,.25,false)
	cache[id]=d.finish();return cache[id]

static func spalls()->ArrayMesh:
	if cache.has("spalls"):return cache.spalls
	var d:=Draft.new()
	_form(d,Vector3(-.04,0,0),[-.013,.044,.095],[1.,.96,.68],.15,.095,6,2.,Color("786b58"),.024)
	_form(d,Vector3(.125,0,-.056),[-.01,.028,.052],[1.,.76,.46],.075,.062,5,.65,Color("877969"),.011)
	_form(d,Vector3(.025,0,.117),[-.007,.035,.065],[1.,.86,.56],.089,.061,6,4.2,Color("686159"),.014)
	cache.spalls=d.finish();return cache.spalls

static func fallen_column()->ArrayMesh:
	if cache.has("fallen_column"):return cache.fallen_column
	var d:=Draft.new()
	_form(d,Vector3.ZERO,[-.01,.17,.22,.75,.80,1.27,1.46],[1.,.97,.78,.70,.74,.66,.63],.49,.49,10,1.1,Color("746958"),.22)
	_limb(d,[Vector3(.46,.22,.21),Vector3(.57,.26,.23),Vector3(.64,.26,.245),Vector3(1.03,.25,.30),Vector3(1.13,.25,.32),Vector3(1.28,.20,.34)],[.215,.265,.242,.235,.258,.175],Color("89795f"),.37,10)
	for i in 3:
		var center:=Vector3(.22+i*.24,0,.34+.06*sin(i*2.))
		_form(d,center,[-.012,.045,.093],[1.,.83,.56],.13,.105,6,i*1.25,Color("817362"),.025)
	cache.fallen_column=d.finish();return cache.fallen_column
