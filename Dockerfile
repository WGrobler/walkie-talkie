# syntax=docker/dockerfile:1

# ---- Build stage ----
FROM node:22-bookworm-slim AS build
WORKDIR /app

# Build tools for the native dependency (better-sqlite3), in case a prebuilt
# binary is unavailable for this platform.
RUN apt-get update \
  && apt-get install -y --no-install-recommends python3 make g++ \
  && rm -rf /var/lib/apt/lists/*

# Install deps first for better layer caching. Workspace package manifests must
# be present before `npm ci` so the workspace links resolve.
COPY package.json package-lock.json ./
COPY hub/package.json hub/
COPY mcp-server/package.json mcp-server/
COPY subsystems/slack-bot/package.json subsystems/slack-bot/
RUN npm ci

# Build only the hub workspace.
COPY . .
RUN npm run build --workspace=hub

# ---- Runtime stage ----
FROM node:22-bookworm-slim AS runtime
ENV NODE_ENV=production
WORKDIR /app

# Copy installed dependencies (incl. compiled better-sqlite3 binding) and the
# compiled hub output only — no source, no dev tooling.
COPY --from=build /app/node_modules ./node_modules
COPY --from=build /app/package.json ./package.json
COPY --from=build /app/hub/package.json ./hub/package.json
COPY --from=build /app/hub/dist ./hub/dist

# Container defaults. HUB_HOST=0.0.0.0 is required so the published port is
# reachable from the host; the DB lives on the mounted /data volume.
ENV PORT=9559 \
    HUB_HOST=0.0.0.0 \
    WALKIE_TALKIE_DB_PATH=/data/walkie-talkie.db

EXPOSE 9559
VOLUME ["/data"]

CMD ["node", "hub/dist/index.js"]
