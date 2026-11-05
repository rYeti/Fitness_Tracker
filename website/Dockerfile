# The marketing website on Dokploy (docs/web-hosting-dokploy.md): the folder as it is,
# no build step, behind nginx.conf.
FROM nginx:alpine
COPY . /usr/share/nginx/html
COPY nginx.conf /etc/nginx/conf.d/default.conf
EXPOSE 80
