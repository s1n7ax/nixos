# beszel-hub-prepare: get the hub's data ready before it starts. Runs as the
# hub's user in its data directory.
#
#   beszel-hub-prepare <viewer email> <config.yml> <public key file>
#
# - creates the database on the first start, with the account that visitors
#   view the dashboard as, and makes that account read-only at every start
# - points the hub at the config.yml that names the server and its token
# - writes the public half of the hub's key where the agent reads it

viewer=$1
config=$2
public_key=$3
data=beszel_data

mkdir -p "$data"

# The first migration makes this account and an administrator. Nobody signs in
# to either, so the password is random and not kept.
USER_EMAIL=$viewer USER_PASSWORD=$(openssl rand -hex 32) beszel-hub migrate up

sqlite3 -bail "$data/data.db" ".timeout 10000" \
  "UPDATE users SET role = 'readonly' WHERE role != 'readonly'"

ln -sfn "$config" "$data/config.yml"

[ -s "$data/id_ed25519" ] ||
  ssh-keygen -q -t ed25519 -N "" -C "" -f "$data/id_ed25519"
ssh-keygen -y -f "$data/id_ed25519" >"$public_key"
chmod 644 "$public_key"
