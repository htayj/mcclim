(in-package "CLIM-USER")

(defvar *log* *trace-output*)

(defun note (control &rest arguments)
  (format *log* "~&~?~%" control arguments)
  (finish-output *log*))

(defmethod graph::pop-accept-items :around ((graph graph::basic-graph) stream window)
  (declare (ignore stream window))
  (call-next-method)
  (setf (graph::name graph) 'changed)
  (note "SHOWN"))

(defmethod graph::popup-accept-from-presentation :around
    ((graph graph::basic-graph) stream presentation)
  (declare (ignore stream presentation))
  (let ((name (graph::name graph)))
    (multiple-value-bind (graph abortedp) (call-next-method)
      (note "~:[EDITED~;CANCELLED~] AND ~:[CHANGED~;RESTORED~]"
            abortedp (eq name (graph::name graph)))
      (frame-exit *application-frame*)
      (values graph abortedp))))

(graph:make-demo-frame :wait-until-done t)
