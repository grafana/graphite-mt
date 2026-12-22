FROM ubuntu:26.04@sha256:a8417def3fc37c2d8cf513fe69ef871d415a45a27847779fae461c5047710edd AS build

ENV DEBIAN_FRONTEND=noninteractive
ENV TZ=UTC

RUN apt-get update && apt-get -y install \
    build-essential \
    libffi-dev \
    libcairo2-dev \
    git \
    wget \
    python3 \
    python3-dev \
    python3-venv \
    apache2 \
    apache2-dev \
    curl

WORKDIR /opt/graphite
COPY .commit_sha .commit_sha

RUN python3 -m venv /opt/graphite \
  && /opt/graphite/bin/pip install https://github.com/graphite-project//graphite-web/tarball/$(cat .commit_sha) \
  && /opt/graphite/bin/pip install pycairo \
  && /opt/graphite/bin/pip install https://github.com/grafana/django-statsd/tarball/master \
  && /opt/graphite/bin/pip install mod_wsgi \
  && cp -r /opt/graphite/lib/python3.14/site-packages/opt/graphite/webapp/* /opt/graphite/webapp/ \
  && cp /opt/graphite/conf/graphite.wsgi.example /opt/graphite/conf/graphite.wsgi \
  && find /opt/graphite/webapp ! -perm -a+r -exec chmod a+r {} \; \
  && mkdir -p /opt/graphite/storage /opt/graphite/storage/log/webapp

# Security updates
RUN /opt/graphite/bin/pip install --upgrade setuptools wheel jaraco.context

RUN /opt/graphite/bin/pip uninstall --yes pip

FROM ubuntu:26.04@sha256:a8417def3fc37c2d8cf513fe69ef871d415a45a27847779fae461c5047710edd

ENV DEBIAN_FRONTEND=noninteractive
ENV TZ=UTC

# A new value on every build, so the upgrade below always runs instead of being restored from the layer cache.
ARG APT_CACHE_BUST

RUN apt-get update && \
    apt-get -y upgrade && \
    apt-get -y install python3 apache2 libcairo2 libffi8 libpython3.14 tzdata fontconfig && \
    rm -rf /var/lib/apt/lists/* && \
    # cairo runs as www-data, which cannot write a fontconfig cache; without a prebuilt one every render logs an error
    fc-cache -f && \
    # we don't need the snakeoil certs in our setup, and they are flagged as insecure
    rm -rf /etc/ssl/private/ssl-cert-snakeoil.* && \
    # pebble ships in the base image but is unused
    rm -f /usr/bin/pebble

COPY --from=build /opt/graphite /opt/graphite
COPY run.sh /run.sh
COPY local_settings.py /opt/graphite/webapp/graphite/local_settings.py

# configure apache
COPY vhost.conf /etc/apache2/sites-available/graphite.conf
RUN /opt/graphite/bin/mod_wsgi-express install-module > /etc/apache2/mods-available/wsgi.load && \
    a2dissite 000-default && a2ensite graphite && a2enmod wsgi && a2enmod headers && a2enmod rewrite && mkdir /opt/graphite/run && \
    mkdir -p /var/run/apache2

EXPOSE 80

CMD ["/run.sh"]
