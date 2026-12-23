class_name Tags
## Queries for hierarchical content tags (SPEC.md section 13).


## Returns whether [param tag] is [param query] or one of its descendants:
## the query "weapon" matches "weapon" and "weapon.shotgun", but not "weaponry".
static func matches(tag: String, query: String) -> bool:
	return not query.is_empty() and (tag == query or tag.begins_with(query + "."))


## Returns whether any of [param tags] matches [param query].
static func any_match(tags: Array[String], query: String) -> bool:
	for tag: String in tags:
		if matches(tag, query):
			return true
	return false
