# Separate Users

`SEPARATE_USERS=true` is for an installation whose users are strangers to each other. The default, `false`, is for users who work together, such as the staff of one hotel, school or company.

| Stack | Service | Setting | Effect |
| :--- | :--- | :--- | :--- |
| Application | `fbmcp-c` | `Access__SeparateUsers` | Every user has only their own dashboards and reports. Calls about other users and about the installation need the `operator` role. |
| Application | `daph` | `SEPARATE_USERS`, written to `config.json` as `separateUsers` | Hides sharing and the settings pages about the installation from customers. |
| Auth | `fbmcp-a` | `Access__SeparateUsers` | Only operators and admins find other users by name. |

Set it in the `.env` of both stacks. `docker-compose.real-estate.yml` and `docker-compose.auth.real-estate.yml` set it themselves ([real-estate-cloud.md](./real-estate-cloud.md)).

`FBMCPC_MONITORING=false` switches off alerts, traces and the service map in `fbmcp-c` (`Monitoring__Enabled`).
