#!/bin/sh
# https://ctarbide.github.io/pages/2024/2024-02-05_12h00m11_hello-worlds/
# https://github.com/ctarbide/coolscripts/blob/master/bin/nofake-exec.nw
set -eu; set -- "${0}" --ba-- "${0}" "$@" --ea--
SH=${SH:-sh -eu}; export SH
exec nofake-exec.sh --error -Rprog "$@" -- ${SH}
exit 1

This is a live literate program.

<<project name>>=
starred
@

[[<<runner repos>>]] is the GIT_WORK_TREE of the directory containing
this very file from the parent directory's perspective.

While building the runner image, the docker build context directory is
set to the parent directory, this is required because [[<<source repos>>]]
must also live alongside [[<<runner repos>>]].

<<runner repos>>=
maguowei_starred__runner
@

[[<<source repos>>]] must also exist in the parent directory (..)
alongside [[<<runner repos>>]].

<<source repos>>=
maguowei_starred.git
<<source branch>>=
master
@

<<copy project and it's runner>>=
<<COPY>> "<<source repos>>/" project.git/
<<COPY>> "<<runner repos>>/" runner/
@

<<other dependencies>>=
<<COPY>> "aio-libs_aiohttp.git/" aiohttp.git/
<<COPY>> "nodejs_llhttp.git/" llhttp.git/
@

[[aiohttp]] is a special dependency that requires gcc, see
requirements.txt, it is built in isolation

<<aiohttp tag>>=
v3.9.4
@

https://hub.docker.com/_/alpine

<<cloner image>>=
docker.io/alpine:3.23
@

https://hub.docker.com/_/python

<<builder image - aiohttp>>=
docker.io/library/python:3.10-trixie
<<runner image>>=
docker.io/library/python:3.10-slim-trixie
@

<<project runner image>>=
runner_of_<<project name>>:latest
@

<<sanity check>>=
if ! docker image inspect '<<runner image>>' >/dev/null 2>&1; then
    echo 'Error, image "''<<runner image>>''" not found.' 1>&2
    exit 1
fi
if [ ! -d "${thisparentdir}/<<runner repos>>" ]; then
    echo "Error, \"${thisparentdir}/<<runner repos>>\" does not exist." 1>&2
    exit 1
fi
if [ ! -d "${thisparentdir}/<<source repos>>" ]; then
    echo "Error, \"${thisparentdir}/<<source repos>>\" does not exist." 1>&2
    exit 1
fi
@

<<get absolute path>>=
perl -MFile::Spec::Functions=rel2abs,canonpath \
    -le'print canonpath(rel2abs(\$ARGV[0]))' --
@

<<prog>>=
thispath=`<<get absolute path>> "${1}"`; shift  # the initial script
thisprog=${thispath##*/}
thisdir=${thispath%/*}
thisdirbasename=${thisdir##*/}
thisparentdir=${thisdir%/*}
cd "${thisdir}"
<<sanity check>>
dockerfile="${thisdirbasename}/00build_Dockerfile"
cd "${thisparentdir}"
set --
set -- "$@" -RDockerfile -o"${dockerfile}"
set -- "$@" "${thispath}" --skip-append-output
set -- "$@" --
set -- "$@" docker image build --progress=plain
set -- "$@" -t '<<project runner image>>' -f "${dockerfile}"
nofake-exec.sh --error "$@" .
@

<<COPY>>=
COPY --chown=${USER_ID}:${GROUP_ID}
@

<<Dockerfile - repo-cloner>>=
FROM "<<cloner image>>" AS repo-cloner
ARG USER=docker
ARG USER_ID=1000
ARG GROUP_ID=1000
RUN set -eux; apk add --no-cache git shadow; \
    addgroup -g ${GROUP_ID} ${USER}; \
    adduser -D -u ${USER_ID} -G ${USER} -s /bin/bash docker
USER ${USER}
ENV USER=${USER} \
    LOGNAME=${USER}
ENV HOME=/home/${USER}
WORKDIR /stage
<<copy project and it's runner>>
RUN set -eux; cd runner; \
    git submodule init; \
    git config "submodule.<<project name>>.url" /stage/project.git; \
    git -c protocol.file.allow=always submodule update; \
    git repack -d; git prune
@

<<Dockerfile - repo-cloner SKIP>>=
<<other dependencies>>
RUN set -eux; \
    git clone aiohttp.git; \
    cd aiohttp; \
    git checkout -b "exclusive_for_<<project name>>" "<<aiohttp tag>>"; \
    git submodule init; \
    git config "submodule.vendor/llhttp.url" /stage/llhttp.git; \
    git -c protocol.file.allow=always submodule update
@

[[buildpack-deps]] bundles a custom python3 from source that already
includes [[pip]] and [[venv]]

[[nodejs]] and [[npm]] are required due to [[llhttp]] generating
C sources with [[nodejs]]

<<Dockerfile - build aiohttp - preamble>>=
FROM <<builder image - aiohttp>> AS aiohttp-build
ENV DEBIAN_FRONTEND=noninteractive
ARG USER=docker
ARG USER_ID=1000
ARG GROUP_ID=1000
RUN set -eux; apt-get update; \
    apt-get install -y --no-install-recommends nodejs npm; \
    groupadd -g ${GROUP_ID} ${USER}; \
    useradd -m -u ${USER_ID} -g ${USER} -s /bin/bash docker; \
    apt-get clean; \
    rm -rf /var/lib/apt/lists/*
# block npm's public registry
RUN npm config set registry http://127.0.0 --global
USER ${USER}
ENV USER=${USER} \
    LOGNAME=${USER}
ENV HOME=/home/${USER}
ENV VENV=${HOME}/venv
RUN set -eux; python3 -m venv "${VENV}"
@

<<Dockerfile - build aiohttp SKIP>>=
<<Dockerfile - build aiohttp - preamble>>
RUN set -eux; "${VENV}/bin/pip" install --upgrade pip
<<COPY>> --from=repo-cloner /stage/aiohttp/ /stage/aiohttp/
WORKDIR /stage/aiohttp
RUN set -eux; . "${VENV}/bin/activate"; make install
RUN set -eux; "${VENV}/bin/pip" show aiohttp
@

<<Dockerfile - build aiohttp>>=
<<Dockerfile - build aiohttp - preamble>>
RUN set -eux; "${VENV}/bin/pip" install --disable-pip-version-check --no-cache-dir aiohttp==3.9.4
@

<<Dockerfile - runner>>=
FROM <<runner image>>
ENV DEBIAN_FRONTEND=noninteractive
ARG USER=docker
ARG USER_ID=1000
ARG GROUP_ID=1000
RUN set -eux; apt-get update; \
    apt-get install -y --no-install-recommends passwd; \
    groupadd -g ${GROUP_ID} ${USER}; \
    useradd -m -u ${USER_ID} -g ${USER} -s /bin/bash docker; \
    apt-get clean; \
    rm -rf /var/lib/apt/lists/*
USER ${USER}
ENV USER=${USER} \
    LOGNAME=${USER}
ENV HOME=/home/${USER}
ENV VENV=${HOME}/venv
<<COPY>> --from=aiohttp-build ${HOME}/venv/ "${VENV}/"
<<COPY>> --from=repo-cloner /stage/runner/ "${HOME}/runner/"
WORKDIR "${HOME}/runner/starred"
RUN set -eux; "${VENV}/bin/pip" install --disable-pip-version-check --no-cache-dir -r ../requirements.txt
ENV PYTHONPATH="${HOME}/runner/starred"
ENTRYPOINT ["/bin/sh", "-eu", "-c", "~/runner/dispatch.sh \"$@\"", "--"]
CMD ["/bin/sh", "-c", "~/runner/help.sh"]
@

<<Dockerfile>>=
<<Dockerfile - repo-cloner>>
<<Dockerfile - build aiohttp>>
<<Dockerfile - runner>>
@
