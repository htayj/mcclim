(in-package "CLIM-USER")

(asdf:load-system "mcclim-clx-fb")
(setf clim-internals::*default-server-path* '(:clx-fb))

(load (merge-pathnames "../window-place/app.lisp" *load-truename*))
