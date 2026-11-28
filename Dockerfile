# Imagen única del backend de Arkana: los 6 microservicios del monorepo en un contenedor.
# Se construye en la nube con:  az acr build --registry <acr> --image arkana-backend:<tag> .
FROM node:22-alpine

ENV NODE_ENV=production
WORKDIR /app

# Dependencias primero (aprovecha la caché de capas)
COPY package.json package-lock.json ./
COPY packages/shared/package.json packages/shared/
COPY services/api-gateway/package.json services/api-gateway/
COPY services/auth-service/package.json services/auth-service/
COPY services/user-service/package.json services/user-service/
COPY services/card-service/package.json services/card-service/
COPY services/matchmaking-service/package.json services/matchmaking-service/
COPY services/match-service/package.json services/match-service/
RUN npm ci --omit=dev && npm cache clean --force

# Código y SQL (esquema + semillas que ejecuta scripts/migrate.js al arrancar)
COPY packages packages
COPY services services
COPY scripts scripts
COPY *.sql ./

# Sin privilegios de root
USER node
EXPOSE 3000
HEALTHCHECK --interval=30s --timeout=5s --start-period=60s CMD wget -qO- http://127.0.0.1:3000/health || exit 1
CMD ["node", "scripts/start-cloud.js"]
