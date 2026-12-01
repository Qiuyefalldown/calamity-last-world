extends SceneTree
const Graph = preload("res://scripts/route_graph.gd")
func _initialize():
	for s in range(5):
		var g = Graph.generate(s,0)
		print("seed",s," layers=",g.layers," edges=",g.edges)
	quit()
