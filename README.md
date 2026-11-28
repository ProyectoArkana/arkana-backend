# Arkana TCG - Backend

Servidor del juego de cartas coleccionables **Arkana TCG**. Las cartas son físicas y llevan un chip **NFC**: el jugador las escanea con la aplicación móvil para armar su equipo y combatir en línea en batallas **1 vs 1** por turnos.

Este repositorio contiene el backend completo: una arquitectura de **microservicios en un monorepo** (Node.js y PostgreSQL), la infraestructura como código para **Azure** (Terraform) y los datos del catálogo de cartas. La aplicación móvil se encuentra en el repositorio [`ArkanaMobile`](https://github.com/ProyectoArkana/ArkanaMobile).

**Estado:** prototipo funcional (MVP) desplegado en Azure.

---

## Tabla de contenido

1. [Descripción funcional](#descripción-funcional)
2. [Arquitectura](#arquitectura)
3. [Tecnologías](#tecnologías)
4. [Requisitos](#requisitos)
5. [Instalación local](#instalación-local)
6. [Variables de entorno](#variables-de-entorno)
7. [Base de datos y catálogo de cartas](#base-de-datos-y-catálogo-de-cartas)
8. [Ejecución y scripts](#ejecución-y-scripts)
9. [API REST](#api-rest)
10. [Protocolo en tiempo real (WebSockets)](#protocolo-en-tiempo-real-websockets)
11. [Reglas del juego](#reglas-del-juego)
12. [Pruebas](#pruebas)
13. [Despliegue en Azure](#despliegue-en-azure)
14. [Conexión desde la aplicación móvil](#conexión-desde-la-aplicación-móvil)
15. [Seguridad](#seguridad)
16. [Estructura del repositorio](#estructura-del-repositorio)
17. [Solución de problemas](#solución-de-problemas)
18. [Flujo de trabajo con Git](#flujo-de-trabajo-con-git)
19. [Limitaciones conocidas y trabajo futuro](#limitaciones-conocidas-y-trabajo-futuro)

---

## Descripción funcional

1. **Cuenta.** El usuario se registra o inicia sesión y recibe un token JWT.
2. **Galería.** Cada carta física que escanea se valida contra el registro de chips y se desbloquea en su galería personal, que es informativa y persistente.
3. **Emparejamiento.** El jugador entra a una cola que lo conecta con otro jugador en una sala 1 vs 1.
4. **Selección de equipo.** Cada jugador escanea las **5 cartas** de su equipo. El equipo es efímero: solo vive en la memoria del servidor mientras dura la partida.
5. **Combate.** En cada turno ambos jugadores eligen en secreto una acción: **atacar**, **cambiar** de carta o activar uno de sus **2 escudos**. El servidor resuelve el turno y envía a cada jugador su vista del estado.
6. **Resultado.** Gana quien deja sin vida a las 5 cartas del rival. Solo el resultado final se guarda en el historial y actualiza victorias y derrotas.

Las cartas **no tienen dueño**: se pueden prestar e intercambiar. El identificador del chip (`nfc_id`) solo sirve para comprobar que la carta es auténtica y para obtener sus atributos del catálogo.

---

## Arquitectura

Toda la comunicación de la aplicación, tanto REST como WebSockets, entra por un único punto: el **API Gateway** (puerto 3000).

```mermaid
flowchart LR
  APP[Aplicación móvil<br/>React Native] -->|HTTPS REST| GW
  APP -->|WSS /ws/queue| GW
  APP -->|WSS /ws/battle| GW

  subgraph Backend
    GW[api-gateway :3000<br/>JWT, rate limit, proxy]
    AUTH[auth-service :3001]
    USERS[user-service :3002]
    CARDS[card-service :3003]
    QUEUE[matchmaking-service :3004]
    MATCH[match-service :3005]
  end

  GW --> AUTH
  GW --> USERS
  GW --> CARDS
  GW --> QUEUE
  GW --> MATCH
  QUEUE -->|POST /internal/matches| MATCH

  AUTH --> DB[(PostgreSQL)]
  USERS --> DB
  CARDS --> DB
  MATCH --> DB
```

| Componente | Puerto | Responsabilidad |
|---|---|---|
| `api-gateway` | 3000 | Único punto de entrada. Verifica el JWT, inyecta la identidad del usuario, aplica límites de peticiones y redirige REST y WebSockets. |
| `auth-service` | 3001 | Registro e inicio de sesión. Emite JWT sin estado (sin tablas de sesión). |
| `user-service` | 3002 | Perfil, victorias, derrotas e historial de partidas. |
| `card-service` | 3003 | Catálogo, validación de chips NFC y galería personal. |
| `matchmaking-service` | 3004 | Cola de emparejamiento en memoria (Socket.IO). Al emparejar, solicita una sala a `match-service`. |
| `match-service` | 3005 | Selección de equipo y combate 1 vs 1 con servidor autoritativo (Socket.IO). Persiste solo el resultado final. |
| `packages/shared` | - | Código común: conexión a PostgreSQL, JWT, lectura del `.env`, normalización de UID NFC y middleware. |

### Decisiones de diseño

- **Servidor autoritativo.** El cliente solo envía intenciones (`attack`, `shield`, `switch`). El servidor calcula el daño, el orden de los turnos y el resultado, por lo que el cliente no puede alterar las reglas. Los `nfc_id` nunca se envían a la aplicación.
- **Identidad derivada del JWT.** El gateway descarta cualquier encabezado de identidad que envíe el cliente y agrega el suyo a partir del token. Los WebSockets validan el token en el handshake.
- **Estado de juego en memoria.** La cola de emparejamiento y las partidas viven en memoria, de acuerdo con la especificación de equipos efímeros. Por ello el backend se ejecuta en **una sola instancia**.
- **Una única base de datos relacional.** PostgreSQL guarda usuarios, catálogo, chips, galería e historial. No hay tablas de sesión.
- **Comunicación interna protegida.** `matchmaking-service` crea salas en `match-service` mediante una ruta interna protegida con `INTERNAL_API_KEY`.

---

## Tecnologías

| Área | Tecnología | Motivo |
|---|---|---|
| Lenguaje y entorno | Node.js 22 | Un solo lenguaje para todos los servicios; `fetch` y `node:test` nativos. |
| Servicios HTTP | Express 5 | Ligero y conocido; suficiente para APIs REST pequeñas. |
| Tiempo real | Socket.IO 4 | Salas, reconexión y eventos sobre WebSockets para el emparejamiento y el combate. |
| Gateway | http-proxy-middleware, express-rate-limit | Proxy de REST y WebSockets desde un único puerto, con límite de peticiones. |
| Autenticación | jsonwebtoken, bcryptjs | JWT sin estado y contraseñas con hash. |
| Base de datos | PostgreSQL 16 (pg) | Modelo relacional con integridad referencial y transacciones para los resultados. |
| Monorepo | npm workspaces, concurrently, nodemon | Dependencias compartidas y arranque de los 6 servicios con un comando. |
| Contenedores | Docker, Docker Compose | Base de datos local reproducible e imagen única para la nube. |
| Nube | Azure Container Apps, Azure Database for PostgreSQL, Azure Container Registry, Log Analytics | Contenedores administrados con HTTPS, base de datos administrada y monitoreo. |
| Infraestructura como código | Terraform (azurerm 4.x) | Creación y destrucción reproducible de toda la infraestructura. |

---

## Requisitos

| Herramienta | Versión | Uso |
|---|---|---|
| Node.js | 22 o superior | Ejecutar los servicios. |
| npm | 10 o superior | Instalar dependencias (workspaces). |
| Docker y Docker Compose v2 | Reciente | Levantar PostgreSQL en local y construir la imagen. |
| Git | Cualquiera | Clonar el repositorio. |
| Azure CLI y Terraform | 2.60+ / 1.6+ | Solo para el despliegue en Azure. |

```bash
node -v
npm -v
docker --version
docker compose version
```

---

## Instalación local

```bash
# 1. Clonar el repositorio
git clone https://github.com/ProyectoArkana/arkana-backend.git
cd arkana-backend

# 2. Crear el archivo de entorno y definir secretos propios
cp .env.example .env            # En PowerShell: Copy-Item .env.example .env

# 3. Levantar PostgreSQL en Docker (puerto 5433)
docker compose up -d

# 4. Instalar las dependencias de todos los servicios
npm install

# 5. Crear el esquema y cargar el catálogo y los chips (idempotente)
npm run db:migrate

# 6. Arrancar los 6 servicios en modo desarrollo
npm run dev
```

Para comprobar que el servidor funciona, abre <http://localhost:3000/health>. Debe responder:

```json
{"service":"api-gateway","status":"up"}
```

---

## Variables de entorno

Todos los servicios leen un único archivo `.env` en la raíz del monorepo. La plantilla es `.env.example`.

| Variable | Valor por defecto | Descripción |
|---|---|---|
| `NODE_ENV` | `development` | Con `production` se exige definir `JWT_SECRET` e `INTERNAL_API_KEY`. |
| `JWT_SECRET` | Valor de desarrollo | Secreto para firmar los tokens. Obligatorio en producción. |
| `INTERNAL_API_KEY` | Valor de desarrollo | Clave de la comunicación interna entre servicios. Obligatoria en producción. |
| `DB_HOST` | `localhost` | Servidor de PostgreSQL. |
| `DB_PORT` | `5433` en `.env.example` | Puerto de PostgreSQL. Docker Compose lo publica en el 5433. |
| `DB_USER`, `DB_PASSWORD`, `DB_NAME` | `arkana_admin`, `secretpassword`, `arkana_db` | Credenciales; coinciden con `docker-compose.yml`. |
| `DATABASE_URL` | - | Alternativa a las variables anteriores: `postgres://usuario:clave@host:5432/base`. |
| `DB_SSL` | `false` | `true` para conexiones cifradas (obligatorio en Azure). |
| `DB_SSL_STRICT` | `false` | `true` para validar además el certificado del servidor. |
| `DB_POOL_MAX` | `5` | Conexiones máximas por servicio. |
| `GATEWAY_PORT` | `3000` | Puerto del API Gateway. |
| `AUTH_SERVICE_URL` ... `MATCH_SERVICE_URL` | `http://127.0.0.1:3001` ... `3005` | Direcciones internas a las que redirige el gateway. |
| `TRUST_PROXY` | Sin definir | Número de proxies de confianza. Necesario detrás de un balanceador para que el límite de peticiones use la IP real del cliente. |
| `MAX_COPIES_PER_CARD` | `2` | Veces que el mismo chip puede incluirse en un equipo (1 = sin repetir, 5 = sin límite). |
| `DISCONNECT_GRACE_SECONDS` | `30` | Segundos que un jugador puede estar desconectado antes de perder la partida. |
| `RUN_MIGRATIONS` | `true` | Solo en contenedor: con `false`, `start:cloud` no ejecuta las migraciones al arrancar. |

Cada servicio interno usa su propio puerto (`AUTH_PORT=3001`, `USER_PORT=3002`, `CARD_PORT=3003`, `MATCHMAKING_PORT=3004`, `MATCH_PORT=3005`). Los valores por defecto ya son esos.

El contenedor de PostgreSQL se publica en el **5433** en lugar del 5432 para evitar conflictos con instalaciones locales de PostgreSQL. Si el 5432 está libre y se prefiere usarlo, hay que cambiar tanto `docker-compose.yml` como `DB_PORT`.

---

## Base de datos y catálogo de cartas

### Modelo de datos

| Tabla | Contenido |
|---|---|
| `users` | `id` (UUID), `email`, `username`, `password_hash`, `wins`, `losses`. |
| `cards` | Catálogo: nombre, elemento, `hp`, `mana`, `attack`, `defense`, `speed` y la habilidad (`skill_name`, `skill_mana_cost`, `skill_power`). Incluye campos solo visuales: `slug`, `art`, `rarity` (0 común a 3 legendaria), `lore` e `image_url`. |
| `element_effectiveness` | Multiplicadores de daño entre elementos. |
| `nfc_tags` | Chip físico (`nfc_id`) asociado a una carta del catálogo. No registra dueños. |
| `user_gallery` | Cartas que cada usuario ha escaneado alguna vez. |
| `match_history` | Resultados finales: jugadores, ganador y fecha. |

Elementos: `FUEGO`, `AGUA`, `AIRE`, `TIERRA`, `PLANTA`.

### Scripts SQL

`npm run db:migrate` ejecuta los siguientes archivos en orden. Todos son idempotentes (`IF NOT EXISTS` y `ON CONFLICT`), así que se pueden ejecutar tantas veces como se quiera sin duplicar datos.

| Orden | Archivo | Contenido |
|---|---|---|
| 1 | `init-db.sql` | Esquema, tabla de efectividad elemental y 10 cartas de ejemplo. |
| 2 | `seed-cartas.sql` | Las 6 cartas físicas del proyecto y sus chips NFC. |
| 3 | `seed-cartas-v3.sql` | 33 cartas del diseño visual V3 y las columnas `slug`, `rarity` y `lore`. Lo genera `tools/gen_catalog.py`. |
| 4 | `seed-arte-fisicas.sql` | Columna `art`: asocia cada carta física con su ilustración en la aplicación. |

También se pueden cargar manualmente:

```bash
docker exec -i arkana_db psql -U arkana_admin -d arkana_db < seed-cartas.sql
```

### Chips registrados

| Chip | Carta | Elemento |
|---|---|---|
| `9A8FD110` | Pájaro de Fuego | FUEGO |
| `9A940C11` | Rabito | TIERRA |
| `6A66BB10` | Oso PoderOSO | AIRE |
| `A38034E2` | Ballena | AGUA |
| `4A7E1D11` | Zorrito | PLANTA |
| `C3DE7996` | Jeff | AGUA |

### Registrar un chip nuevo

```bash
npm run tag:register -- list                          # catálogo con id, slug y chips asociados
npm run tag:register -- 04A1B2C3D4E5F6 3              # chip -> carta con id 3
npm run tag:register -- 04A1B2C3D4E5F6 "Oso PoderOSO" # por nombre
npm run tag:register -- 04A1B2C3D4E5F6 fenix_igneo    # por slug
```

El UID se normaliza a hexadecimal en mayúsculas sin separadores (`04:a1:b2` se guarda como `04A1B2`). Para conocer el UID que lee un teléfono, puede usarse cualquier aplicación de lectura NFC.

### Administración de la base local

```bash
docker compose up -d                                       # iniciar
docker compose down                                        # detener conservando los datos
docker compose down -v                                     # detener y borrar los datos
docker exec -it arkana_db psql -U arkana_admin -d arkana_db  # consola SQL
```

Con un cliente gráfico (DBeaver, pgAdmin): servidor `localhost`, puerto `5433`, base `arkana_db`, usuario `arkana_admin`, contraseña `secretpassword`.

---

## Ejecución y scripts

| Comando | Descripción |
|---|---|
| `npm run dev` | Arranca los 6 servicios con recarga automática (nodemon). |
| `npm start` | Arranca los 6 servicios sin recarga. |
| `npm run start:cloud` | Ejecuta las migraciones y arranca los 6 servicios en un solo proceso supervisor; es el punto de entrada del contenedor. |
| `npm run dev:gateway`, `dev:auth`, `dev:users`, `dev:cards`, `dev:queue`, `dev:match` | Arranca un solo servicio. |
| `npm run db:migrate` | Crea o actualiza el esquema y carga el catálogo y los chips. |
| `npm run tag:register -- ...` | Registra chips NFC. |
| `npm test` | Ejecuta las pruebas del motor de combate. |

Estado de cada servicio:

```bash
for p in 3000 3001 3002 3003 3004 3005; do curl -s localhost:$p/health; echo; done
```

Prueba rápida sin la aplicación:

```bash
# Crear una cuenta (la respuesta incluye el token)
curl -s -X POST http://localhost:3000/api/auth/register \
  -H "Content-Type: application/json" \
  -d '{"username":"prueba","email":"prueba@test.com","password":"123456"}'

# Escanear una carta con el token obtenido
curl -s -X POST http://localhost:3000/api/cards/scan \
  -H "Authorization: Bearer <TOKEN>" -H "Content-Type: application/json" \
  -d '{"nfc_id":"9A8FD110"}'
```

En PowerShell se debe usar `curl.exe` en lugar de `curl`, o bien `Invoke-RestMethod`.

---

## API REST

Todas las rutas pasan por el gateway. Excepto `/api/auth/*` y `/health`, requieren el encabezado `Authorization: Bearer <jwt>`. Los errores responden con el formato `{ "error": "mensaje" }`.

| Método | Ruta | Descripción |
|---|---|---|
| POST | `/api/auth/register` | `{username, email, password}` devuelve `{user, token}` (201). 409 si el correo o el usuario ya existen. |
| POST | `/api/auth/login` | `{email, password}` devuelve `{user, token}`. 401 si las credenciales no son válidas. |
| GET | `/api/users/me` | Perfil con `wins` y `losses`. |
| GET | `/api/users/me/history?limit=20` | Últimas partidas: resultado (`WIN` o `LOSS`), rival y fecha. |
| GET | `/api/cards` | Catálogo completo. |
| GET | `/api/cards/:id` | Una carta del catálogo. |
| POST | `/api/cards/scan` | `{nfc_id}`: valida el chip, devuelve la carta y la desbloquea en la galería (`newly_unlocked`). 404 si el chip no está registrado. |
| GET | `/api/cards/gallery` | Cartas que el usuario ha escaneado. |
| GET | `/api/cards/effectiveness` | Tabla de multiplicadores elementales. |
| GET | `/health` | Estado del gateway. Cada servicio expone también `/health` en su puerto. |

Validaciones de registro: usuario de 3 a 30 caracteres (letras, números o guion bajo), correo válido y contraseña de al menos 6 caracteres. Los tokens expiran a los 7 días.

Límites de peticiones por IP: 600 cada 15 minutos en `/api` y 40 intentos cada 15 minutos en `/api/auth`.

---

## Protocolo en tiempo real (WebSockets)

Se usa Socket.IO a través del gateway. El JWT se envía en el handshake:

```js
io(GATEWAY_URL, { path: '/ws/battle', auth: { token }, transports: ['websocket'] });
```

### Cola de emparejamiento (`/ws/queue`)

| Cliente a servidor | Servidor a cliente |
|---|---|
| `join_queue` | `queue_joined {playersInQueue}` |
| `leave_queue` | `queue_error {message}` |
| | `match_found {matchId, opponent: {userId, username}}` |

### Batalla (`/ws/battle`)

| Cliente a servidor | Descripción |
|---|---|
| `match:join {matchId}` | Entra a la sala, o vuelve a entrar tras una desconexión. |
| `picks:submit {nfcIds: [5]}` | Confirma el equipo. Cada chip se valida contra `nfc_tags`. |
| `battle:action {type, toIndex?}` | `attack`, `shield` o `switch` (con `toIndex`). |
| `match:forfeit` | Abandona la partida. |

| Servidor a cliente | Descripción |
|---|---|
| `match:state` | Vista personalizada de la partida: estado, fase, turno, cartas propias, cartas del rival (desde el inicio del combate), escudos, registro de eventos y ganador. |
| `match:error {code, message}` | Acción rechazada, por ejemplo `NO_MANA`, `NO_SHIELDS`, `UNKNOWN_CARD`, `BAD_DECK`, `DUPLICATE_CARD` o `ALREADY_CHOSEN`. |

Ciclo de estados de una partida: `PICKING`, luego `IN_PROGRESS` (fases `CHOOSING` y `REPLACING`) y por último `FINISHED`. Si ambos jugadores se desconectan, la partida termina como `ABANDONED`.

---

## Reglas del juego

Las reglas están en `services/match-service/src/game/engine.js`, un módulo puro sin sockets ni base de datos, cubierto por pruebas automatizadas.

- **Equipo.** 5 cartas escaneadas en la fase de selección: una activa y el resto en la banca. El mismo chip puede repetirse hasta `MAX_COPIES_PER_CARD` veces, y cada copia combate de forma independiente.
- **Turnos simultáneos.** Ambos jugadores eligen en secreto. El servidor resuelve en este orden: cambios, escudos y ataques por velocidad. Si el más rápido deja fuera de combate al rival, el ataque del rival no ocurre; un empate de velocidad se decide al azar.
- **Escudos.** Exactamente 2 por jugador y partida. Bloquean el 100 % del daño entrante de ese turno, sin importar el poder ni el elemento.
- **Daño.** `Daño = (Poder de ataque - Defensa del defensor) x Multiplicador elemental`, redondeado y con un mínimo de 1 si el ataque conecta. El poder de ataque es el ataque de la carta más el poder de su habilidad.
- **Efectividad elemental.** Ciclo Agua > Fuego > Planta > Tierra > Aire > Agua: x2 con ventaja, x0.5 con desventaja y x1 en el resto de los casos.
- **Maná.** Cada habilidad cuesta maná, y la carta activa recupera 1 punto por turno. Si un jugador no tiene ninguna acción posible, pierde el turno automáticamente para que la partida no se bloquee.
- **Carta caída.** Su dueño elige un reemplazo de la banca antes de continuar.
- **Victoria.** Gana quien deja sin vida a las 5 cartas del rival. El resultado y las estadísticas se guardan en una sola transacción.
- **Desconexión.** Hay `DISCONNECT_GRACE_SECONDS` para reconectar; si el jugador no vuelve, gana el rival.

---

## Pruebas

### Pruebas unitarias del motor de combate

```bash
npm test
```

Ejecuta 22 pruebas con `node:test`. Hay una por regla: fórmula de daño, daño mínimo, efectividad elemental, orden por velocidad y empates, escudos, cambios, fase de reemplazo, maná, condición de victoria, abandono, prevención de bloqueos, datos visuales y copias del mismo chip. No requieren base de datos.

### Prueba de extremo a extremo

El flujo completo se verificó contra PostgreSQL 16 con los 6 servicios en ejecución:

- registro, inicio de sesión y rechazo de peticiones sin token;
- catálogo, efectividad, escaneo de chips válidos y falsos, y galería;
- emparejamiento de dos jugadores y una partida completa por WebSockets con un chip repetido;
- registro del resultado en el historial y actualización de victorias y derrotas.

---

## Despliegue en Azure

La infraestructura se define con Terraform en `infra/terraform` y se despliega con un solo comando:

```powershell
az login
powershell -ExecutionPolicy Bypass -File infra\deploy.ps1
```

Recursos que se crean:

| Recurso | Función |
|---|---|
| Azure Container Apps | Ejecuta la imagen del backend con HTTPS y WebSockets; una réplica. |
| Azure Database for PostgreSQL Flexible Server 16 | Base de datos administrada, con conexión cifrada y respaldos de 7 días. |
| Azure Container Registry | Almacena las imágenes Docker versionadas. |
| Log Analytics | Centraliza los registros de los contenedores. |

El script construye la imagen con el `Dockerfile` de la raíz, la publica en el registro y aplica Terraform. Al terminar imprime la URL pública del API. Al arrancar, el contenedor ejecuta las migraciones de forma automática.

Si la suscripción no ofrece PostgreSQL en la región principal, la base de datos puede crearse en otra región:

```powershell
powershell -ExecutionPolicy Bypass -File infra\find-db-region.ps1
powershell -ExecutionPolicy Bypass -File infra\deploy.ps1 -DbLocation centralus
```

Operación y retiro de la infraestructura:

```powershell
powershell -File infra\logs.ps1                                         # registros en vivo
powershell -ExecutionPolicy Bypass -File infra\destroy.ps1 -DbLocation centralus   # eliminar todo
```

La guía completa, con el diagrama de infraestructura y las decisiones de diseño, está en [`infra/README.md`](infra/README.md).

---

## Conexión desde la aplicación móvil

La aplicación solo necesita llegar al API Gateway. Se configura en `ArkanaMobile/src/api/config.ts`:

| Escenario | Configuración |
|---|---|
| Nube (Azure) | `CLOUD_URL = 'https://<api_url de Terraform>'`. Funciona desde cualquier red. |
| Local por USB | `CLOUD_URL = ''`, `HOST = 'localhost'` y `adb reverse tcp:3000 tcp:3000`. |
| Local por Wi-Fi | `CLOUD_URL = ''` y `HOST` con la IP de la computadora. Ambos equipos en la misma red y el puerto 3000 permitido en el firewall. |

Los puertos 3001 a 3005 y el de PostgreSQL son internos y no deben exponerse.

---

## Seguridad

- Contraseñas almacenadas con hash (bcrypt) y tokens JWT con expiración.
- En producción, el servidor no arranca sin `JWT_SECRET` ni `INTERNAL_API_KEY`.
- Identidad tomada siempre del token, nunca de datos enviados por el cliente.
- Límite de peticiones por IP, con un límite más estricto en autenticación.
- En Azure: HTTPS obligatorio, conexión cifrada a PostgreSQL, firewall de la base limitado a servicios de Azure, secretos generados por Terraform y almacenados como secretos del Container App, y contenedor sin privilegios de administrador.
- `.env`, `*.tfstate` y `.terraform/` están excluidos del control de versiones.

---

## Estructura del repositorio

```
arkana-backend/
├── Dockerfile                  # Imagen única con los 6 servicios
├── docker-compose.yml          # PostgreSQL local (puerto 5433)
├── init-db.sql                 # Esquema, efectividad y cartas de ejemplo
├── seed-cartas.sql             # Cartas físicas y chips NFC
├── seed-cartas-v3.sql          # Catálogo V3 (generado)
├── seed-arte-fisicas.sql       # Arte de las cartas físicas
├── .env.example                # Plantilla de variables de entorno
├── package.json                # Workspaces y scripts
├── infra/
│   ├── README.md               # Guía de despliegue en Azure
│   ├── deploy.ps1              # Construye, publica y despliega
│   ├── destroy.ps1             # Elimina la infraestructura
│   ├── find-db-region.ps1      # Busca regiones con PostgreSQL disponible
│   ├── logs.ps1                # Registros en vivo
│   └── terraform/              # main.tf, variables.tf, outputs.tf, versions.tf
├── scripts/
│   ├── migrate.js              # Ejecuta los scripts SQL en orden
│   ├── start-cloud.js          # Supervisor del contenedor
│   └── register-tag.js         # Registro de chips NFC
├── tools/
│   └── gen_catalog.py          # Genera seed-cartas-v3.sql desde el diseño V3
├── packages/
│   └── shared/                 # Base de datos, JWT, entorno, utilidades
└── services/
    ├── api-gateway/            # Proxy, JWT, límites de peticiones, WebSockets
    ├── auth-service/           # Registro e inicio de sesión
    ├── user-service/           # Perfil e historial
    ├── card-service/           # Catálogo, escaneo NFC, galería
    ├── matchmaking-service/    # Cola de emparejamiento
    └── match-service/          # Motor de combate, sockets y pruebas
        ├── src/game/           # engine.js (reglas), manager.js, view.js
        └── test/               # engine.test.js
```

---

## Solución de problemas

| Síntoma | Causa y solución |
|---|---|
| `ECONNREFUSED 127.0.0.1:5432` | `DB_PORT` no coincide con el puerto publicado por Docker. Usar `DB_PORT=5433` en `.env`. |
| `No such container: arkana_db` | El contenedor no existe. Ejecutar `docker compose up -d` en la raíz del repositorio. |
| `address already in use` en el puerto 5432 | Otro PostgreSQL usa ese puerto. Mantener el 5433 o detener el otro servicio. |
| `relation "users" does not exist` | Falta el esquema. Ejecutar `npm run db:migrate`. |
| El gateway responde 401 | Falta el encabezado `Authorization: Bearer <token>` o el token expiró. |
| `Carta no reconocida` al escanear | El chip no está en `nfc_tags`. Registrarlo con `npm run tag:register`. |
| `Ya tienes una partida en curso` | La aplicación se cerró durante una partida. Se libera tras `DISCONNECT_GRACE_SECONDS`. |
| `JWT_SECRET es obligatorio en producción` | Con `NODE_ENV=production` hay que definir `JWT_SECRET` e `INTERNAL_API_KEY`. |
| Azure: `The value of the 'Version' should be in: []` | La suscripción no ofrece PostgreSQL en esa región. Usar `find-db-region.ps1` y `-DbLocation`. |
| Azure: el API no responde | Revisar los registros con `infra\logs.ps1`. El primer arranque tarda en ejecutar las migraciones. |

---

## Flujo de trabajo con Git

- `main`: versión estable y desplegada.
- `develop`: rama de integración.
- Ramas de trabajo por integrante o funcionalidad (`Marcos-Dev`, `feat/...`, `fix/...`), integradas mediante Pull Request.

Los mensajes de commit siguen la convención [Conventional Commits](https://www.conventionalcommits.org/es/v1.0.0/):

| Prefijo | Uso |
|---|---|
| `feat:` | Nueva funcionalidad. |
| `fix:` | Corrección de un error. |
| `refactor:` | Cambio interno sin alterar el comportamiento. |
| `test:` | Pruebas. |
| `docs:` | Documentación. |
| `build:` | Dependencias, Docker o empaquetado. |
| `ci:` | Integración y despliegue continuos o infraestructura. |
| `chore:` | Mantenimiento general. |

---

## Limitaciones conocidas y trabajo futuro

| Limitación | Impacto | Mejora propuesta |
|---|---|---|
| Partidas y cola en memoria | No se puede escalar a más de una réplica; un reinicio cancela las partidas en curso. | Mover el estado a Redis y usar el adaptador de Socket.IO para varias instancias. |
| Los 6 servicios en un contenedor | Despliegue sencillo, pero los servicios escalan juntos. | Un Container App por servicio, con comunicación interna en la red del entorno. |
| Credenciales del registro de imágenes | Se usan las credenciales de administrador del ACR. | Identidad administrada con el rol AcrPull. |
| Estado de Terraform local | Solo lo tiene quien despliega. | Backend remoto en Azure Storage con bloqueo de estado. |
| Sin canalización CI/CD | Las pruebas y el despliegue se ejecutan manualmente. | GitHub Actions para ejecutar las pruebas y desplegar desde `main`. |
| Sin renovación de tokens | Al expirar el token (7 días) hay que iniciar sesión otra vez. | Tokens de renovación con rotación. |
