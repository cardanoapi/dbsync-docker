#!/bin/bash
set -euo pipefail

### generate pgpass file

gen_pgpass="$(find /nix/store  -maxdepth 1 -name '*gen-pgpass' -print -quit)"
export PGPASSFILE=/configuration/pgpass
# gen-pgpass does nothing when PGPASSFILE is already set (db-sync 13.8 and later)
env -u PGPASSFILE "$gen_pgpass"


### set libpq env variables

export PGHOST=$(cut -d ":" -f 1 "${PGPASSFILE}")
export PGPORT=$(cut -d ":" -f 2 "${PGPASSFILE}")
export PGDATABASE=$(cut -d ":" -f 3 "${PGPASSFILE}")
user=$(cut -d ":" -f 4 "${PGPASSFILE}")
if [ "$user" != "*" ]; then
  export PGUSER=$user
fi;


export CARDANO_NODE_SOCKET_PATH="/node-ipc/node.socket"

mkdir -p log-dir


### set configuration home based on the network

CONFIG_HOME="/environments"
if [ -z "${NETWORK:-}" ]; then
  echo "NETWORK is not set, defaulting to mainnet"
  NETWORK="mainnet"
else
  IS_NETWORK_ENV_SET="1"
  echo "NETWORK is set to $NETWORK"
fi

# Convert NETWORK to lowercase
NETWORK=$(echo "$NETWORK" | tr '[:upper:]' '[:lower:]')

if [ ! -d "$CONFIG_HOME/$NETWORK" ]; then
  echo "Invalid network: $NETWORK"
  ## list known networks
  echo "Known networks are:"
  ls -1 $CONFIG_HOME
  exit 1
  
fi


DEFAULT_NETWORK_CONFIG="$CONFIG_HOME/$NETWORK/db-sync-config.json"
if [[ -z "${DB_SYNC_CONFIG:-}" ]]; then
  DB_SYNC_CONFIG="$DEFAULT_NETWORK_CONFIG"

elif [[ -z "${IS_NETWORK_ENV_SET:-}" ]]; then # dbsync config is set and network is not
  DB_SYNC_CONFIG="$DEFAULT_NETWORK_CONFIG"

else  ## both NETWORK and DB_SYNC_CONFIG are set

  MERGED_CONFIG="$CONFIG_HOME/$NETWORK/merged-config.json"

  # take the keys from config file and insert them into the default config
  echo 'update_json' "$DB_SYNC_CONFIG" \
      "$CONFIG_HOME/$NETWORK" \
      "$MERGED_CONFIG"
  
  update_json "$DB_SYNC_CONFIG" \
      "$DEFAULT_NETWORK_CONFIG" \
      "$MERGED_CONFIG"
  DB_SYNC_CONFIG="$MERGED_CONFIG"
fi


# db-sync 13.7 replaced --disable-ledger with a config option.
# The new file stays in the network's folder, because the config refers to files next to it.
if [[ "${DISABLE_LEDGER:-N}" == "Y" ]]; then
  NO_LEDGER_CONFIG="$CONFIG_HOME/$NETWORK/no-ledger-config.json"
  jq '.insert_options.ledger = "disable"' "$DB_SYNC_CONFIG" > "$NO_LEDGER_CONFIG"
  DB_SYNC_CONFIG="$NO_LEDGER_CONFIG"
fi


### optionally wait until the node has reached the newest block in the database

WAIT_FOR_NODE_SYNC=$(echo -n "${WAIT_FOR_NODE_SYNC:-}" | tr '[:upper:]' '[:lower:]')

if [[ "$WAIT_FOR_NODE_SYNC" =~ ^(y|yes|1|true)$ ]]; then
  until [ -S "$CARDANO_NODE_SOCKET_PATH" ]; do
    echo "Waiting for $CARDANO_NODE_SOCKET_PATH"
    sleep 10
  done

  if [ "$NETWORK" == "mainnet" ]; then
    NETWORK_ID=(--mainnet)
  else
    NETWORK_ID=(--testnet-magic "$(jq -r '.networkMagic' "$CONFIG_HOME/$NETWORK/shelley-genesis.json")")
  fi

  # A new database has no block table yet. psql then prints an error and there is nothing to wait for.
  DB_BLOCK=$(psql -tA -c 'select max(block_no) from block;' || true)
  [[ "$DB_BLOCK" =~ ^[0-9]+$ ]] || DB_BLOCK=0

  NODE_BLOCK=0
  while [ "$NODE_BLOCK" -lt "$DB_BLOCK" ]; do
    NODE_BLOCK=$(cardano-cli query tip "${NETWORK_ID[@]}" | jq -r '.block' || true)
    [[ "$NODE_BLOCK" =~ ^[0-9]+$ ]] || NODE_BLOCK=0
    echo "Waiting for the node: block $NODE_BLOCK of $DB_BLOCK"
    [ "$NODE_BLOCK" -ge "$DB_BLOCK" ] || sleep 10
  done
fi


SCHEMA_DIR=$(find /nix/store -maxdepth 1 -type d -name '*-schema' -print -quit)


echo '>' cardano-db-sync \
  --config "$DB_SYNC_CONFIG" \
  --socket-path "$CARDANO_NODE_SOCKET_PATH" \
  --schema-dir ${SCHEMA_DIR} \
  --state-dir /var/lib/cexplorer \
  ${EXTRA_DB_SYNC_ARGS:-}

exec cardano-db-sync \
  --config "$DB_SYNC_CONFIG" \
  --socket-path "$CARDANO_NODE_SOCKET_PATH" \
  --schema-dir ${SCHEMA_DIR} \
  --state-dir /var/lib/cexplorer \
  ${EXTRA_DB_SYNC_ARGS:-}
