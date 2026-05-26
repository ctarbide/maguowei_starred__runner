#!/bin/sh
# https://ctarbide.github.io/pages/2024/2024-02-05_12h00m11_hello-worlds/
# https://github.com/ctarbide/coolscripts/blob/master/bin/nofake-exec.nw
set -eu; set -- "${0}" --ba-- "${0}" "$@" --ea--
SH=${SH:-sh -eu}; export SH
exec nofake-exec.sh --error -Rprog "$@" -- ${SH}
exit 1

This is a live literate program.

<<project name>>=
openssl
<<repos (optional local copy)>>=
${thisdir}/../openssl_openssl.git
<<repos (official)>>=
https://github.com/openssl/openssl.git
<<branch>>=
master
@

<<pyca.cryptography rel dir>>=
../pyca_cryptography.git
<<krb5 rel dir>>=
../krb5_krb5.git
<<gost-engine rel dir>>=
../gost-engine_engine.git
<<wycheproof rel dir>>=
../google_wycheproof.git
<<tlsfuzzer rel dir>>=
../tlsfuzzer_tlsfuzzer.git
<<python-ecdsa rel dir>>=
../tlsfuzzer_python-ecdsa.git
<<tlslite-ng rel dir>>=
../tlsfuzzer_tlslite-ng.git
<<oqs-provider rel dir>>=
../open-quantum-safe_oqs-provider.git
<<cloudflare-quiche rel dir>>=
../cloudflare_quiche.git
<<fuzz/corpora rel dir>>=
../openssl_fuzz-corpora.git
<<pkcs11-provider rel dir>>=
../latchset_pkcs11-provider.git
@

<<prefix>>=
${HOME}/local-<<project name>>
@

<<main dir>>=
${HOME}/Ephemeral/build/<<project name>>
@

<<source dir>>=
<<main dir>>
@

<<dist dir base>>=
${thisdir}/dist
@

for void-musl-builder:latest look at
https://gist.github.com/ctarbide/fc2f271b6d57a87be378727ff0d0ffb9

<<builder image>>=
void-musl-builder:latest
<<builder image SKIP>>=
docker.io/library/buildpack-deps:sid
@

<<Dockerfile>>=
<<Dockerfile for void-musl-builder:latest>>
<<Dockerfile SKIP>>=
<<Dockerfile for buildpack-deps:sid>>
@

<<project builder image>>=
builder_of_<<project name>>:latest
@

<<extract sources>>=
if [ ! -f "<<source dir>>/.git/config" ]; then
    if [ -d "<<repos (optional local copy)>>" ]; then
        git clone -b "<<branch>>" "<<repos (optional local copy)>>" "<<source dir>>"
    else
        git clone --depth 1 -b "<<branch>>" "<<repos (official)>>" "<<source dir>>"
    fi
fi
@

<<symlink sandbox>>=
if [ -d "${thisdir}/.git" -a ! -d "<<source dir>>__git-sandbox" ]; then
    if [ -h "<<source dir>>__git-sandbox" ]; then
        rm -fv "<<source dir>>__git-sandbox"
    fi
    ln -s "${thisdir}/.git" "<<source dir>>__git-sandbox"
fi
@

<<function checkout>>=
checkout(){
    file=$1
    if ! git-sandbox.sh status --porcelain "${file}" | perl -lane'exit 0 if m{^[AM] }}{exit 1'; then
        git-sandbox.sh checkout "${file}"
        chmod a-w "${file}"
    fi
}
@

<<checkout sidecar>>=
cd "<<source dir>>"
# checkout some_file
@

builds using a docker image

<<build on docker>>=
cd "<<source dir>>"
set --
set -- "$@" -e USER=docker
set -- "$@" -e LOGNAME=docker
set -- "$@" -e HOME=/tmp/docker
set -- "$@" -e PREFIX="<<prefix>>"
set -- "$@" -e thisdir="${thisdir}"
set -- "$@" -e thispath="${thispath}"
set -- "$@" -e stamp="${stamp}"
set -- "$@" -e distdir=/var/dist
set -- "$@" -v "${thisdir}:${thisdir}:ro"
set -- "$@" -v "${HOME}/Downloads/coolscripts:/opt/coolscripts:ro"
set -- "$@" -v "${distdir}:/var/dist:rw"
if [ x"${INTERACTIVE_INSPECT:-no}" = xyes ]; then
    set -- "$@" -e INTERACTIVE_INSPECT=yes -it
fi
docker-cwd.sh --rm "$@" \
    "<<project builder image>>" \
    sh -eux -c '
        PATH=/opt/coolscripts/bin:${PATH};
        exec nofake-exec.sh --error -R"build and install" "${thispath}" -- sh -eux
    '
@

<<prog sanity check>>=
if ! docker image inspect '<<builder image>>' >/dev/null 2>&1; then
    echo 'Error, image "''<<builder image>>''" not found.'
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
cd "${thisdir}"

<<prog sanity check>>

<<function localstamp>>
<<function checkout>>

stamp=`localstamp`
distdir="<<dist dir base>>/${stamp}"

mkdir -p "<<source dir>>" "${distdir}<<prefix>>"

# for future reference
cp -a "${thispath}" "${distdir}<<prefix>>/${thisprog}.ref"
chmod 0444 "${distdir}<<prefix>>/${thisprog}.ref"

<<extract sources>>
<<setup git submodules>>
<<symlink sandbox>>
<<checkout sidecar>>
<<build custom builder image>>
<<build on docker>>
<<cleanup>>
@

<<Dockerfile for void-musl-builder:latest>>=
FROM <<builder image>>
ARG USER_ID=1000
ARG GROUP_ID=1000
RUN set -eux; xbps-install -Suy shadow; \
    groupadd -g ${GROUP_ID} docker; \
    useradd -m -u ${USER_ID} -g docker -s /bin/bash docker
@

<<Dockerfile for buildpack-deps:sid>>=
FROM <<builder image>>
ENV DEBIAN_FRONTEND=noninteractive
ARG USER_ID=1000
ARG GROUP_ID=1000
RUN set -eux; apt-get update; \
    apt-get install -y --no-install-recommends passwd texinfo \
        cmake build-essential groff man-db; \
    groupadd -g ${GROUP_ID} docker; \
    useradd -m -u ${USER_ID} -g docker -s /bin/bash docker; \
    apt-get clean; \
    rm -rf /var/lib/apt/lists/*
@

<<build custom builder image>>=
cd "${thisdir}"
nofake-exec.sh --error -RDockerfile -o00build_Dockerfile "${thispath}" --skip-append-output -- \
    docker image build --progress=plain -t '<<project builder image>>' -f 00build_Dockerfile .
@

<<function localstamp>>=
localstamp(){ date '+%Y-%m-%d_%Hh%Mm%S'; }
@

<<function are_we_good>>=
are_we_good(){ check=$1; shift; perl -wsle'
open(my $fh, q{|-}, @ARGV) or die $!;
select((select($fh),$|++)[0]);
my $last; while (<STDIN>) {
    chomp($last = $_);
    next if $last eq $check;
    print $fh $last;
}; exit 1 if $last ne $check;' -- -check="${check}" "$@"; }
@

<<configure>>=
if [ ! -f configdata.pm ]; then
    ./Configure -D_FILE_OFFSET_BITS=64 -DLARGEFILE_SOURCE=1 \
        --prefix="${PREFIX}" \
        --openssldir="${PREFIX}/etc/ssl" \
        --libdir=lib
fi
@

<<make SKIP>>=
make -j4
<<make>>=
make
@

<<install and package>>=
distprefix="${distdir}${PREFIX}"
cp -av "${buildlog}" "${distprefix}"
make DESTDIR="${distdir}" install
(
    cd "${distprefix}"
    tar -czf "${distdir}/<<project name>>_${stamp}.tar.gz" *
    cd "${distdir}"
    rm -rf "${distprefix}"
)
@

<<maybe interactive inspect>>=
if [ x"${INTERACTIVE_INSPECT:-no}" = xyes ]; then
    bash
    exit 1
fi
@

this runs inside docker, see 'build on docker' chunk for details

<<build and install>>=
set -x
<<function localstamp>>
<<function are_we_good>>
<<maybe interactive inspect>>
buildlog="00build_<<project name>>_${stamp}.log"
check="all good for pid $$"
(
    localstamp
    <<configure>>
    localstamp
    <<make>>
    localstamp
    echo "${check}"
) 2>&1 | are_we_good "${check}" tee "${buildlog}"
localstamp
<<install and package>>
localstamp
@

this runs right after docker

<<cleanup>>=
(
    cd "<<dist dir base>>"
    mv "${stamp}/<<project name>>_${stamp}.tar.gz" .
    rm -f "<<project name>>_latest.tar.gz"
    ln -s "<<project name>>_${stamp}.tar.gz" "<<project name>>_latest.tar.gz"
    rm -rf "${stamp}"
)
@

`git submodule init` is idempotent and preserves customizations, it's
main action is `.gitmodules -> .git/config` so that customizations are
allowed

<<git submodule init>>=
git submodule init
@

<<git submodule update>>=
git -c protocol.file.allow=always submodule update
@

<<customize submodule - pyca.cryptography>>=
if [ -d "${thisdir}/<<pyca.cryptography rel dir>>" ]; then
    git config "submodule.pyca.cryptography.url" "${thisdir}/<<pyca.cryptography rel dir>>"
fi
@

<<customize submodule - krb5>>=
if [ -d "${thisdir}/<<krb5 rel dir>>" ]; then
    git config "submodule.krb5.url" "${thisdir}/<<krb5 rel dir>>"
fi
@

<<customize submodule - gost-engine>>=
if [ -d "${thisdir}/<<gost-engine rel dir>>" ]; then
    git config "submodule.gost-engine.url" "${thisdir}/<<gost-engine rel dir>>"
fi
@

<<customize submodule - wycheproof>>=
if [ -d "${thisdir}/<<wycheproof rel dir>>" ]; then
    git config "submodule.wycheproof.url" "${thisdir}/<<wycheproof rel dir>>"
fi
@

<<customize submodule - tlsfuzzer>>=
if [ -d "${thisdir}/<<tlsfuzzer rel dir>>" ]; then
    git config "submodule.tlsfuzzer.url" "${thisdir}/<<tlsfuzzer rel dir>>"
fi
@

<<customize submodule - python-ecdsa>>=
if [ -d "${thisdir}/<<python-ecdsa rel dir>>" ]; then
    git config "submodule.python-ecdsa.url" "${thisdir}/<<python-ecdsa rel dir>>"
fi
@

<<customize submodule - tlslite-ng>>=
if [ -d "${thisdir}/<<tlslite-ng rel dir>>" ]; then
    git config "submodule.tlslite-ng.url" "${thisdir}/<<tlslite-ng rel dir>>"
fi
@

<<customize submodule - oqs-provider>>=
if [ -d "${thisdir}/<<oqs-provider rel dir>>" ]; then
    git config "submodule.oqs-provider.url" "${thisdir}/<<oqs-provider rel dir>>"
fi
@

<<customize submodule - cloudflare-quiche>>=
if [ -d "${thisdir}/<<cloudflare-quiche rel dir>>" ]; then
    git config "submodule.cloudflare-quiche.url" "${thisdir}/<<cloudflare-quiche rel dir>>"
fi
@

<<customize submodule - fuzz/corpora>>=
if [ -d "${thisdir}/<<fuzz/corpora rel dir>>" ]; then
    git config "submodule.fuzz/corpora.url" "${thisdir}/<<fuzz/corpora rel dir>>"
fi
@

<<customize submodule - pkcs11-provider>>=
if [ -d "${thisdir}/<<pkcs11-provider rel dir>>" ]; then
    git config "submodule.pkcs11-provider.url" "${thisdir}/<<pkcs11-provider rel dir>>"
fi
@

<<setup git submodules>>=
cd "<<source dir>>"
<<git submodule init>>
<<customize submodule - pyca.cryptography>>
<<customize submodule - krb5>>
<<customize submodule - gost-engine>>
<<customize submodule - wycheproof>>
<<customize submodule - tlsfuzzer>>
<<customize submodule - python-ecdsa>>
<<customize submodule - tlslite-ng>>
<<customize submodule - oqs-provider>>
<<customize submodule - cloudflare-quiche>>
<<customize submodule - fuzz/corpora>>
<<customize submodule - pkcs11-provider>>
<<git submodule update>>
@
