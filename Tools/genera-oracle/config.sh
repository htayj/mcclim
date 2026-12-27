MUSEUM=${MUSEUM:?must name a checkout of lisp-machine-container-museum}
ARCHIVE=${ARCHIVE:-$HOME/opengenera2.tar.bz2}
SESSION=${SESSION:-mcclim-oracle}
STATE_ROOT=$MUSEUM/build/genera-computer-use
SESSION_DIR=$STATE_ROOT/$SESSION
DRIVER=$STATE_ROOT/$SESSION-driver
WORK=$SESSION_DIR/application-media/work/mcclim-oracle
GUEST_WORK=DIS-EMB-HOST:/work/mcclim-oracle
