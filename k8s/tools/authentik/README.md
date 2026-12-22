# authentik (identity provider / SSO)

[authentik](https://goauthentik.io) on k3s at **https://auth.kshlab.xyz**:
single sign-on (OIDC, SAML, LDAP, forward auth) for the apps in this cluster.

| File | What |
| --- | --- |
| `kustomization.yaml` | Deployed by Argo CD as app `authentik-config` (defined in [`argocd/clusters/k3s/tools/authentik.yaml`](../../../argocd/README.md)) |
| `external-secret.yaml` | `authentik-secrets` from Bitwarden (ESO): authentik's whole config (secret key, Postgres, first admin) |
| `postgres.yaml` | Postgres 17 StatefulSet `authentik-postgres` (5Gi local-path volume) |
| `middleware.yaml` | Traefik HTTP→HTTPS redirect |

The server and worker are the official Helm chart (`authentik` 2026.11.1),
app `authentik` in the same Argo CD file. It needs no Redis (since 2025.10),
and the chart's bundled Bitnami Postgres stays off.

## One-time setup

1. Create the secrets in Bitwarden Secrets Manager (project `cinfra-hub`):

   | Bitwarden secret | Value |
   | --- | --- |
   | `authentik-secret-key` | `openssl rand -base64 60 \| tr -d '\n'`. **Never change it** after the first start |
   | `authentik-postgres-password` | `openssl rand -hex 24`, letters and digits only |
   | `authentik-bootstrap-email` | email for the first admin, `akadmin` |
   | `authentik-bootstrap-password` | password for `akadmin` |

   ```bash
   bws secret create authentik-secret-key "$(openssl rand -base64 60 | tr -d '\n')" <project-id>
   bws secret create authentik-postgres-password "$(openssl rand -hex 24)" <project-id>
   ```

2. DNS at Porkbun: `A auth → <vm-ip>` (or the wildcard `A * → <vm-ip>`).

3. In Argo CD, sync `authentik-namespace` → `authentik-config` (wait for
   Postgres to be ready) → `authentik`.

4. Log in at https://auth.kshlab.xyz as `akadmin` with the bootstrap
   password. The bootstrap values are only read on the **first** start; after
   that, change the password in authentik.

## Notes

- Upgrade: bump `targetRevision` in `argocd/clusters/k3s/tools/authentik.yaml`
  (chart version = authentik version). Read the release notes first; don't
  skip major versions. Migrations run automatically on start.
- Postgres changes (password, user) only apply when the volume is first
  initialised. To rotate the password later, `ALTER USER` in Postgres and
  update Bitwarden together.
- The database isn't in the GCS backup yet.
- Email (password reset, notifications) is off. To turn it on, add
  `AUTHENTIK_EMAIL__*` keys to `external-secret.yaml`.
