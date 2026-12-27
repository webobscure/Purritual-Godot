extends RefCounted
## Acknowledgement contract: OK means this exact API name has been accepted
## durably by the backend, now or on an earlier retry. Any other Error leaves
## it pending. Backends must be idempotent by API name, including crash/replay.
## No Steam SDK dependency, no networking and no platform credentials here.
func backend_id() -> String:
	return ""

func deliver(_api_name: String) -> Error:
	return ERR_UNAVAILABLE
