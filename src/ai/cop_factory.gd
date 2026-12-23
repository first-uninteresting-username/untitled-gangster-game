class_name CopFactory
## Turns a content entry of type "npc" into the right kind of cop, by its tags.

const RUSHER_TAG: String = "npc.law.police.rusher"


static func create(entry: Dictionary) -> Cop:
	var is_rusher: bool = Tags.any_match(ContentRegistry.tags_of(entry), RUSHER_TAG)
	var cop: Cop = BatonCop.new() if is_rusher else GunCop.new()
	cop.setup(entry)
	return cop
