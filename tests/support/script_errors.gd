## Shared by every check: a script error aborts the function it is in, which then returns "" and would
## print OK. This logger counts them so that `verdict` turns such a run into a FAIL.
extends Logger

var _first := ""
var _count := 0


func _init() -> void:
	OS.add_logger(self)


## The check's own failure, else the script errors raised since this object was created, else "".
func verdict(failed: String) -> String:
	if not failed.is_empty() or _count == 0:
		return failed
	return "%d script error(s), first: %s" % [_count, _first]


func _log_error(_function: String, file: String, line: int, code: String, rationale: String,
		_editor_notify: bool, error_type: int, _backtraces: Array) -> void:
	if error_type != Logger.ERROR_TYPE_SCRIPT:
		return
	if _count == 0:
		_first = "%s (%s:%d)" % [rationale if not rationale.is_empty() else code, file, line]
	_count += 1
