# Sourced after lib.sh: how the steps call actions, and how the two "whole form" updates are filled in.
R="$M/minimal/api/rest/v1/iron/mkt"
AUTO="$M/minimal/api/rest/auto/v1/iron/mkt/pg/$DB"
# act WHO ROLE ACTION 'JSON'   ->  CODE and BODY
act() { as "$1" "$2"; req POST "$R/$3?version=1" "${FIVE[@]}" -d "$4"; }
# merge 'JSON' 'OVERRIDES'
merge() { python3 -c 'import json,sys; a=json.loads(sys.argv[1]); a.update(json.loads(sys.argv[2])); print(json.dumps(a))' "$1" "$2"; }
# settings_form 'OVERRIDES'          the current settings row, with changes
settings_form() { merge "$(sql_value "SELECT row_to_json(s) FROM settings s" "$DB")" "${1:-{\}}"; }
# provider_form ID 'OVERRIDES'       the provider's current settings; 0, "" and -1 mean "not set"
provider_form() {
  merge "$(sql_value "SELECT json_build_object('name', name, 'phone', phone, 'accepting', accepting, 'radius_km', radius_km,
    'price_per_piece', coalesce(price_per_piece, 0), 'opens_at', coalesce(opens_at, ''), 'closes_at', coalesce(closes_at, ''),
    'weekly_off', coalesce(weekly_off, -1), 'max_active_jobs', coalesce(max_active_jobs, 0), 'min_pieces', coalesce(min_pieces, 0),
    'turnaround_hours', coalesce(turnaround_hours, 0)) FROM providers WHERE id = '$1'" "$DB")" "${2:-{\}}"
}
# the order ids a provider is offered right now
offered() { as "$1" provider; req GET "$AUTO/open_requests?ps=50&pg=0&oy=id.as&fc=id" "${FIVE[@]}"; printf '%s' "$BODY" | python3 -c 'import json,sys; print(" ".join(str(r["id"]) for r in json.load(sys.stdin)))'; }
render() { sed -e "s#__IRON_APP_PASSWORD__#$(state_get iron_app_password)#" -e "s#__IRON_AGENT_ACT_PASSWORD__#$(state_get iron_agent_act_password)#" "$ROOT/definitions/$1.yaml"; }
yaml_doc() { python3 -c 'import json, sys; print(json.dumps({"document": sys.stdin.read()}))'; }
