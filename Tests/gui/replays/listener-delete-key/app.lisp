(in-package "CLIM-USER")

(defmethod read-frame-command :around ((frame clim-listener::listener) &key &allow-other-keys)
  (let ((command (call-next-method)))
    (gui-log:note "COMMAND ~S" command)
    command))

(clim-listener:run-listener :debugger nil)
