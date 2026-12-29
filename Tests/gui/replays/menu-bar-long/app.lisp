(defpackage #:menu-bar-long
  (:use #:clim #:clim-lisp))

(in-package #:menu-bar-long)

(define-application-frame menu-bar-long () ()
  (:pretty-name "Menu bar with long menus")
  (:pane :application)
  (:menu-bar nil))

(define-menu-bar-long-command com-choose ((index 'integer))
  (gui-log:note "CHOSEN ~D" index))

(define-menu-bar-long-command com-leave ()
  (frame-exit *application-frame*))

(defun items (offset &optional (count 60))
  (loop for index below count
        collect (list (format nil "Item ~D" index) :command (list 'com-choose (+ offset index)))))

(make-command-table 'long-menu :menu (items 0) :errorp nil)
(make-command-table 'longer-menu :menu (items 100) :errorp nil)
(make-command-table 'short-menu :menu (items 200 10) :errorp nil)
(make-command-table 'nested-menu :menu '(("Below" :menu longer-menu)) :errorp nil)
(make-command-table 'long-menu-bar
                    :menu '(("Long" :menu long-menu) ("Nested" :menu nested-menu)
                            ("Leave" :command com-leave) ("Ten" :menu short-menu))
                    :errorp nil)

(run-frame-top-level (make-application-frame 'menu-bar-long :width 400 :height 200
                                                            :menu-bar 'long-menu-bar))
(gui-log:note "STOPPED")
