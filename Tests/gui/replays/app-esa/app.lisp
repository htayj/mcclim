(in-package "ESA")

(defmethod (setf message) :after (new-value (pane example-minibuffer-pane))
  (gui-log:note "MESSAGE ~A" (and new-value t)))

(example)
