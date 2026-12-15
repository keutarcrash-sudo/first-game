class_name NetIds
extends RefCounted
## Donne des ids réseau croissants (hôte) aux nœuds : ennemis, pièces, tours, zones.
## L'id est gardé en métadonnée `net_id` sur le nœud.

const META_KEY: StringName = &"net_id"

var _next_id: int = 1


## Retourne l'id du nœud ; en crée un à la première demande.
func id_of(node: Node) -> int:
	var existing: int = peek(node)
	if existing != 0:
		return existing
	var new_id: int = _next_id
	_next_id += 1
	node.set_meta(META_KEY, new_id)
	return new_id


## Retourne l'id déjà donné au nœud, ou 0 s'il n'en a pas.
static func peek(node: Node) -> int:
	if node == null or not node.has_meta(META_KEY):
		return 0
	return int(node.get_meta(META_KEY))
