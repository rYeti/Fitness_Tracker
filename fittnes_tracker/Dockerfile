# Trainer Console web bundle, served by nginx on Dokploy (docs/web-hosting-dokploy.md).
# It packs a bundle that is already built: web.yml builds and tests build/web, then
# builds this image from it, so what is deployed is exactly what the E2E suite ran
# against, and the server never compiles Flutter. Locally:
#   flutter build web --release --no-web-resources-cdn && docker build -t console .
FROM nginx:alpine
COPY build/web /usr/share/nginx/html
COPY nginx.conf /etc/nginx/conf.d/default.conf
EXPOSE 80
