# Redacts secrets and private network details from a doco-cd response before it's committed.
# The repo is public: anything that survives this filter gets published.
#
# Pass extra private strings (domains, hostnames, usernames) with:
#   jq --arg extra "home.lan,nas01,alice" -f scripts/sanitize.jq
# Each is replaced with "example".

# Escape regex metacharacters so extras match literally (e.g. dots in hostnames).
def literal: gsub("(?<c>[.*+?^${}()|\\[\\]\\\\])"; "\\\(.c)");

def secret_key: test("pass|secret|token|apikey|api_key|api-key|auth|credential|cookie|private|signature|ssh|cert"; "i");

def scrub_string($extras):
  # KEY=value pairs (container env, labels): keep the name, hide the value.
  (if test("^[A-Za-z_][A-Za-z0-9_.-]*=") then sub("=.*"; "=REDACTED") else . end)
  # Credentials embedded in URLs: https://user:pass@host -> https://REDACTED@host
  | gsub("(?<s>[a-zA-Z][a-zA-Z0-9+.-]*://)[^/@\\s]+@"; "\(.s)REDACTED@")
  # Email addresses
  | gsub("[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}"; "user@example.com")
  # IPv4 addresses (RFC 5737 documentation address keeps the shape)
  | gsub("\\b(?:[0-9]{1,3}\\.){3}[0-9]{1,3}\\b"; "192.0.2.1")
  # Caller-supplied private strings
  | reduce ($extras[] | select(length > 0)) as $e (.; gsub($e | literal; "example"; "i"));

($extra // "" | split(",") | map(gsub("^\\s+|\\s+$"; ""))) as $extras
| walk(
    if type == "object" then
      with_entries(
        if (.key | secret_key) and (.value | type) == "string" then .value = "REDACTED"
        elif (.key | secret_key) and (.value | type) == "array" then .value = (.value | map(if type == "string" then "REDACTED" else . end))
        else . end
      )
    elif type == "string" then scrub_string($extras)
    else . end
  )
