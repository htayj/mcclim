(when (find-package "MCCLIM-SDL2")
  (load (merge-pathnames "watch-capture.lisp" *load-truename*)))
(load (merge-pathnames "../menu-crossing/app.lisp" *load-truename*))
