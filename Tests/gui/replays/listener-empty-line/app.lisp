(in-package "CLIM-USER")

(defvar *reads* 0)

(defun note (text)
  (gui-log:note "NOTE ~A" text))

(defmethod read-frame-command :around ((frame clim-listener::listener) &key &allow-other-keys)
  (gui-log:note "READ ~D" (incf *reads*))
  (call-next-method))

(clim-listener:run-listener :debugger nil)
