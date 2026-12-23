#!/usr/bin/env bash
# Write WP_ENVIRONMENT_TYPE = development on a WP Engine dev (LINCHPIN-6566).
#
# A WP Engine files copy regenerates wp-config.php without the constant, so
# after the nightly sync's files copy the server says it is production and
# Safety Net refuses to install. This puts it back, and only where:
#
#   1. the deploy is to `development`;
#   2. the server's own install name (WPENGINE_ACCOUNT) is INSTALL_NAME;
#   3. api.linchpin.com says WP Engine calls INSTALL_NAME a development
#      environment (GET /maintenance/hosts/wpengine/installs/{name}).
#
# The third is the one that keeps it off production: WP Engine's server does
# not know its own role. Anything else fails the deploy, writing nothing.
#
# On a development install it also writes WP_DEBUG_DISPLAY = false, unless
# wp-config.php already defines it (LINCHPIN-6670). With no WP_DEBUG and the
# environment type development, WordPress turns WP_DEBUG on, and display
# defaults to on, so every notice and deprecation printed on the page. They
# still reach the server's error log.
#
# Env: ENVIRONMENT, INSTALL_NAME, CLIENT_ID, CLIENT_SECRET, API_URL, SSH_ALIAS.
# WP_PATH overrides sites/<install>, relative to the SSH home (for tests).

set -euo pipefail

fail() {
	echo "::error::$1"
	exit 1
}

# Relative to the SSH user's home: a ~ here would expand on the runner.
WP_PATH="${WP_PATH:-sites/$INSTALL_NAME}"

remote() {
	ssh "$SSH_ALIAS" 'bash -s' <<<"cd $WP_PATH || exit 9; $1"
}

# Keep PHP notices off the page on development. wp config reads and writes
# wp-config.php without loading WordPress, so this works on a site that errors.
# A value already there, true or false, is someone's choice and stays. Display
# is cosmetic, so a failed write warns rather than failing the deploy.
hide_php_notices() {
	if remote "wp config has WP_DEBUG_DISPLAY --type=constant 2>/dev/null"; then
		echo "$INSTALL_NAME already defines WP_DEBUG_DISPLAY. Leaving it as it is."
		return 0
	fi
	echo "➤ Writing WP_DEBUG_DISPLAY = false on $INSTALL_NAME"
	if ! remote "wp config set WP_DEBUG_DISPLAY false --raw --type=constant --anchor='# WP Engine Settings' --placement=before 2>&1 ||
		wp config set WP_DEBUG_DISPLAY false --raw --type=constant 2>&1"; then
		echo "::warning title=Environment type::wp config set could not write WP_DEBUG_DISPLAY on $INSTALL_NAME, so PHP notices still print there."
	fi
}

# 1. The deploy's environment.
if [ "$(printf '%s' "$ENVIRONMENT" | tr '[:upper:]' '[:lower:]')" != "development" ]; then
	fail "WP_ENVIRONMENT_TYPE is written on development only, never on '$ENVIRONMENT'."
fi

if ! [[ "$INSTALL_NAME" =~ ^[a-z][a-z0-9]{2,13}$ ]]; then
	fail "'$INSTALL_NAME' is not a WP Engine install name. Check the development environment's INSTALL_NAME variable."
fi

if [ -z "${CLIENT_ID:-}" ] || [ -z "${CLIENT_SECRET:-}" ]; then
	fail "Writing WP_ENVIRONMENT_TYPE on WP Engine needs the DEPLOYMENTS_API_CLIENT_ID and DEPLOYMENTS_API_CLIENT_SECRET secrets, to ask api.linchpin.com whether $INSTALL_NAME is a development install."
fi

# Already development: nothing to write, and nothing to ask.
TYPE_PHP='echo wp_get_environment_type();'
current=$(remote "wp eval '$TYPE_PHP' 2>/dev/null" | tail -n1 | tr -d '[:space:]') ||
	fail "Could not read the environment type on $INSTALL_NAME."
if [ "$current" = "development" ]; then
	echo "$INSTALL_NAME already says it is development. Nothing to write."
	hide_php_notices
	exit 0
fi
echo "$INSTALL_NAME says it is '${current:-unknown}'. Checking before writing development."

# 2. The server is the install we were told.
ACCOUNT_PHP='echo getenv("WPENGINE_ACCOUNT") ?: ( defined("WPENGINE_ACCOUNT") ? WPENGINE_ACCOUNT : "" );'
account=$(remote "wp eval '$ACCOUNT_PHP' 2>/dev/null" | tail -n1 | tr -d '[:space:]') ||
	fail "Could not read the install name on $INSTALL_NAME's server."
if [ "$account" != "$INSTALL_NAME" ]; then
	fail "The server says it is install '${account:-unknown}', not $INSTALL_NAME, so WP_ENVIRONMENT_TYPE was not written."
fi

# 3. WP Engine calls it a development environment.
# Marks the call as a deploy's for api.linchpin.com's firewall. It is not a
# credential: the API still checks the client.
edge_header=()
if [ -n "${HEADER_SECRET:-}" ]; then
	edge_header=(-H "X-Linchpin-Deploy: $HEADER_SECRET")
fi

token_request=$(jq -n --arg id "$CLIENT_ID" --arg secret "$CLIENT_SECRET" \
	'{grant_type: "client_credentials", client_id: $id, client_secret: $secret}')
token_response=$(curl --fail-with-body --silent --show-error --max-time 20 \
	-X POST "$API_URL/auth/token" ${edge_header[@]+"${edge_header[@]}"} -H 'Content-Type: application/json' --data "$token_request") ||
	fail "api.linchpin.com refused the client, so WP_ENVIRONMENT_TYPE was not written: $token_response"
token=$(jq -r '.access_token // empty' <<<"$token_response")
[ -n "$token" ] || fail "api.linchpin.com issued no token, so WP_ENVIRONMENT_TYPE was not written."
echo "::add-mask::$token"

answer=$(curl --fail-with-body --silent --show-error --max-time 60 --retry 2 --retry-delay 10 \
	${edge_header[@]+"${edge_header[@]}"} \
	-H "Authorization: Bearer $token" \
	"$API_URL/maintenance/hosts/wpengine/installs/$INSTALL_NAME") ||
	fail "api.linchpin.com could not say whether $INSTALL_NAME is a development install, so WP_ENVIRONMENT_TYPE was not written: $answer"

if [ "$(jq -r '.data.development // false' <<<"$answer")" != "true" ]; then
	role=$(jq -r '.data.environment // empty' <<<"$answer")
	fail "WP Engine says $INSTALL_NAME is a '${role:-unnamed}' environment, not a development one, so WP_ENVIRONMENT_TYPE was not written."
fi

# Write it above WP Engine's own block, where wp config set finds an anchor in
# the wp-config.php WP Engine generates; fall back to WordPress's own anchor.
echo "➤ Writing WP_ENVIRONMENT_TYPE = development on $INSTALL_NAME"
remote "wp config set WP_ENVIRONMENT_TYPE development --type=constant --anchor='# WP Engine Settings' --placement=before 2>&1 ||
	wp config set WP_ENVIRONMENT_TYPE development --type=constant 2>&1" ||
	fail "wp config set could not write WP_ENVIRONMENT_TYPE on $INSTALL_NAME."

after=$(remote "wp eval '$TYPE_PHP' 2>/dev/null" | tail -n1 | tr -d '[:space:]') || true
if [ "$after" != "development" ]; then
	fail "After writing it, $INSTALL_NAME says it is '${after:-unknown}', not development."
fi

echo "::notice title=Environment type::$INSTALL_NAME is development again (it said '${current:-unknown}')."
hide_php_notices
