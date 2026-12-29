(defparameter *before-requests* (merge-pathnames "planted.lisp" *load-truename*))
(load (merge-pathnames "../../endurance/app.lisp" *load-truename*))
(gui-log:leave)
