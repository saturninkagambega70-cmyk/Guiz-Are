# QuizArena API — production build (A14).
# Optionnel : build ultra-léger pour hébergement (Render, Railway, Fly, EC2, Docker).
# Le rendez-vous peut être local (sqlite) : la valeur ajoutée ici est l'hébergement.

# 1. Build :
FROM node:24.22.3-slim AS builder
WORKDIR /app
COPY api/package.json api/package-lock.json ./
RUN npm ci --omit=dev 2>/dev/null || (npm install -g npm && npm ci --omit=dev)

# 2. Prod :
FROM node:24.22.3-slim
WORKDIR /app
ENV NODE_ENV=production PORT=4000
COPY --from=builder /app ./
COPY api/src api/dist 2>/dev/null || true
# Build (lazy) : npm run build dans l'image finale
RUN npm run build 2>/dev/null || true
EXPOSE 4000
CMD ["node", "dist/server.js"]
