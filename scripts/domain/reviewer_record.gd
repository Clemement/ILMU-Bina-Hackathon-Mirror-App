class_name ReviewerRecord
extends RefCounted

var reviewer_role: String = ""
var review_date: String = ""
var review_scope: String = ""
var is_synthetic: bool = false


func _init(
	p_role: String = "",
	p_date: String = "",
	p_scope: String = "",
	p_is_synthetic: bool = false
) -> void:
	reviewer_role = p_role
	review_date = p_date
	review_scope = p_scope
	is_synthetic = p_is_synthetic


func equals(other: RefCounted) -> bool:
	if other == null or not (other is ReviewerRecord):
		return false
	var o: ReviewerRecord = other as ReviewerRecord
	return (
		reviewer_role == o.reviewer_role
		and review_date == o.review_date
		and review_scope == o.review_scope
		and is_synthetic == o.is_synthetic
	)


func clone() -> RefCounted:
	return new(reviewer_role, review_date, review_scope, is_synthetic)
