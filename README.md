# dbsync-docker

A ready-to-run [cardano-db-sync](https://github.com/IntersectMBO/cardano-db-sync) image for mainnet, preprod and preview:
`ghcr.io/cardanoapi/cardano-db-sync`

It is the official image plus:

- **Network configs built in.** Pick one with `NETWORK`. They come from [cardano-playground](https://github.com/input-output-hk/cardano-playground/tree/main/docs/environments).
- **Your own db-sync options.** Pass a small JSON file and it is merged into the network's config.
- **Database login from environment variables or Docker secrets.**
- **Automatic builds** of the latest cardano-db-sync release (linux/amd64).

## Run it

You need a PostgreSQL database and a running cardano-node on the same network.

```bash
docker run -d --name db-sync \
  -e NETWORK=preview \
  -e POSTGRES_HOST=postgres -e POSTGRES_PORT=5432 \
  -e POSTGRES_DB=dbsync -e POSTGRES_USER=dbsync \
  -v "$PWD/postgres_password:/run/secrets/postgres_password:ro" \
  -v node-ipc:/node-ipc \
  -v db-sync-state:/var/lib/cexplorer \
  -p 127.0.0.1:8080:8080 \
  ghcr.io/cardanoapi/cardano-db-sync:13.8.0.0
```

| Path or port | Purpose |
| --- | --- |
| `/node-ipc` | Folder with the node's socket, `node.socket` |
| `/var/lib/cexplorer` | Ledger state. Keep it between restarts |
| `8080` | Prometheus metrics |

## Settings

| Variable | Purpose |
| --- | --- |
| `NETWORK` | `mainnet` (default), `preprod` or `preview` |
| `POSTGRES_HOST`, `POSTGRES_PORT` | Database address, required |
| `POSTGRES_DB`, `POSTGRES_USER`, `POSTGRES_PASSWORD` | Database login. If unset, read from `/run/secrets/postgres_db`, `postgres_user` and `postgres_password` |
| `DB_SYNC_CONFIG` | Path to your JSON file. Its top-level keys replace those of the network's config. Only used when `NETWORK` is set |
| `EXTRA_DB_SYNC_ARGS` | Extra arguments for `cardano-db-sync` |

Example for `DB_SYNC_CONFIG` ([all options](https://github.com/IntersectMBO/cardano-db-sync/blob/master/doc/configuration.md)):

```json
{
  "insert_options": {
    "preset": "full",
    "tx_cbor": "enable"
  }
}
```

## Versions

- The image tag is the cardano-db-sync version.
- The latest release is rebuilt every night under the same tag. Pin the digest (`:13.8.0.0@sha256:...`) if you need the exact same image.
- To build another version, run the workflow "Build and Push Docker Image" with `dbsync_ref`, or build it yourself:

```bash
docker build --build-arg DBSYNC_TAG=13.8.0.0 -t cardano-db-sync .
```

- The network configs are fixed to one commit, `PLAYGROUND_REF` in the `Dockerfile`. The current one needs cardano-db-sync 13.8 or newer. Change it together with the version.
