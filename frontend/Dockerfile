FROM node:22-alpine AS build

WORKDIR /frontend

COPY package*.json ./

RUN npm ci

COPY . .

ARG VITE_BACKEND_URL
ARG VITE_GAME_SERVER_URL

ENV VITE_BACKEND_URL=$VITE_BACKEND_URL
ENV VITE_GAME_SERVER_URL=$VITE_GAME_SERVER_URL

RUN test -n "$VITE_BACKEND_URL" && test -n "$VITE_GAME_SERVER_URL"

RUN npm run build


FROM node:22-alpine AS development

WORKDIR /frontend

COPY package*.json ./

RUN npm ci

COPY . .

EXPOSE 8080

CMD ["npm", "run", "dev"]


FROM nginx:1.27-alpine AS production

COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /frontend/dist /usr/share/nginx/html

EXPOSE 80

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD wget -q -O /dev/null http://127.0.0.1/ || exit 1
