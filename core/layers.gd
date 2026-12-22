class_name Layers
extends RefCounted
## Слои физики (битовые маски).

const ENV := 1             # пол, стены
const PLAYER_WEAPON := 2
const OPP_WEAPON := 4
const OPP_BODY := 8        # зоны поражения противника
const TARGET := 16         # мишени
const UI := 32             # панели интерфейса (луч)
const FREE_WEAPON := 64    # брошенное оружие
const RACK := 128          # стойки: держат брошенное оружие, но не цепляют то, что в руках


static func weapon_mask(owner_is_player: bool) -> int:
	if owner_is_player:
		return ENV | OPP_WEAPON | FREE_WEAPON
	return ENV | PLAYER_WEAPON | FREE_WEAPON
