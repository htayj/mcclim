(in-package "ESA")

(defmethod (setf message) :after (new-value (pane example-minibuffer-pane))
  (format *trace-output* "~&MESSAGE ~A~%" (and new-value t))
  (finish-output *trace-output*))

(example)
