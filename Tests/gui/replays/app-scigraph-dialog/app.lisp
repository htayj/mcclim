(in-package "CLIM-USER")

(defun note (text)
  (gui-log:note "~A" text))

(defmethod graph::pop-accept-items :around ((graph graph::basic-graph) stream window)
  (declare (ignore stream window))
  (call-next-method)
  (note "SHOWN"))

(defmethod graph::popup-accept-from-presentation :around
    ((graph graph::basic-graph) stream presentation)
  (declare (ignore stream presentation))
  (multiple-value-bind (graph abortedp) (call-next-method)
    (note (if abortedp "CANCELLED" "EDITED"))
    (frame-exit *application-frame*)
    (values graph abortedp)))

(graph:make-demo-frame :wait-until-done t)
