(defpackage #:graph-separations-probe
  (:use #:clim #:clim-lisp))

(in-package #:graph-separations-probe)

(defvar *separations* '())

(define-application-frame graph-separations-probe ()
  ()
  (:menu-bar nil)
  (:panes (classes :application :scroll-bars nil :display-function 'display-classes)
          (tree :application :scroll-bars nil :display-function 'display-tree))
  (:layouts (default (vertically (:width 900 :height 700)
                       (400 classes)
                       (260 tree)
                       (40 (horizontally ()
                             (make-action "Default" '())
                             (make-action "Genera" '(:generation-separation 20
                                                     :within-generation-separation 10))
                             (make-action "Wide" '(:generation-separation 60
                                                   :within-generation-separation 30))
                             (make-pane 'push-button
                                        :label "Quit"
                                        :activate-callback
                                        (lambda (gadget)
                                          (declare (ignore gadget))
                                          (frame-exit *application-frame*)))))))))

(defun make-action (label separations)
  (make-pane 'push-button
             :label label
             :activate-callback
             (lambda (gadget)
               (declare (ignore gadget))
               (setf *separations* separations)
               (dolist (name '(classes tree))
                 (redisplay-frame-pane *application-frame* name :force-p t))
               (gui-log:note "PROBE ~A" label))))

(defun display-classes (frame stream)
  (declare (ignore frame))
  (if (null *separations*)
      (clim-listener::class-grapher stream (find-class 'number)
                                    #'closer-mop:class-direct-subclasses)
      (let ((clim:*default-generation-separation*
              (getf *separations* :generation-separation))
            (clim:*default-within-generation-separation*
              (getf *separations* :within-generation-separation)))
        (clim-listener::class-grapher stream (find-class 'number)
                                      #'closer-mop:class-direct-subclasses))))

(defun display-tree (frame stream)
  (declare (ignore frame))
  (apply #'format-graph-from-roots (list (find-class 'standard-tree-output-history))
         (lambda (class stream) (princ (class-name class) stream))
         #'closer-mop:class-direct-superclasses
         :stream stream :orientation :vertical :graph-type :dag
         :merge-duplicates t :maximize-generations t
         *separations*))

(run-frame-top-level (make-application-frame 'graph-separations-probe))
