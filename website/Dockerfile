# The marketing website on Dokploy (docs/web-hosting-dokploy.md): the folder as it is,
# no build step, behind nginx.conf.
FROM nginx:alpine
COPY . /usr/share/nginx/html
# Moved, not copied: left in the web root it would be served as /nginx.conf.
RUN mv /usr/share/nginx/html/nginx.conf /etc/nginx/conf.d/default.conf
EXPOSE 80
