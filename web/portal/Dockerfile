FROM node:24-alpine AS build
LABEL nordvik.demo=1
WORKDIR /src
COPY package.json package-lock.json ./
RUN npm ci --no-audit --no-fund --fetch-timeout=20000 --fetch-retries=5
COPY . .
RUN npm run build

FROM nginxinc/nginx-unprivileged:1.29-alpine
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /src/dist /usr/share/nginx/html
