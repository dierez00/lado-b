# syntax=docker/dockerfile:1
# LADO B API production image. Build context: this directory (backend/).

FROM node:22.22.3-slim AS build
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci
COPY . .
# Compiles to /app/build and copies package.json and the lockfile beside it.
RUN node ace build

FROM node:22.22.3-slim AS production-deps
WORKDIR /app
COPY --from=build /app/build/package.json /app/build/package-lock.json ./
RUN npm ci --omit=dev

FROM node:22.22.3-slim
ENV NODE_ENV=production \
    HOST=0.0.0.0 \
    LOG_LEVEL=info
WORKDIR /app
COPY --from=production-deps --chown=node:node /app/node_modules ./node_modules
COPY --from=build --chown=node:node /app/build ./
COPY --chown=node:node docker-entrypoint.sh ./docker-entrypoint.sh
USER node
# Railway injects PORT at run time; 3333 is the local default.
ENV PORT=3333
EXPOSE 3333
CMD ["sh", "./docker-entrypoint.sh"]
