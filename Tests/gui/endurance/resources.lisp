(defpackage "ENDURANCE-RESOURCES"
  (:use "COMMON-LISP")
  (:export "SERVER-RESOURCES"))
(in-package "ENDURANCE-RESOURCES")

;;; The X server says how many resources of each type every client has. That needs no knowledge
;;; of the backend, and counts what the backend has forgotten.

(defun clients (display opcode)
  "The lowest resource id of each client of the X server."
  (xlib::with-buffer-request-and-reply (display opcode nil)
      ((xlib::data 1))
    (let ((numbers (xlib::sequence-get :format xlib::card32 :result-type 'list :index 32
                                       :length (* 2 (xlib::card32-get 8)))))
      (loop for (base nil) on numbers by #'cddr collect base))))

(defun client-resources (display opcode client)
  "A list of atom ids and counts."
  (xlib::with-buffer-request-and-reply (display opcode nil)
      ((xlib::data 2) (xlib::card32 client))
    (xlib::sequence-get :format xlib::card32 :result-type 'list :index 32
                        :length (* 2 (xlib::card32-get 8)))))

(defun server-resources ()
  "A property list of the kinds of resources and their number, for all clients together."
  (let ((display (xlib:open-default-display))
        (totals '()))
    (unwind-protect
         (let ((opcode (or (xlib::query-extension display "X-Resource")
                           (error "The X server has no X-Resource extension"))))
           (dolist (client (clients display opcode))
             (loop for (atom count) on (client-resources display opcode client) by #'cddr
                   do (incf (getf totals (xlib:atom-name display atom) 0) count)))
           (loop for (name count) on totals by #'cddr
                 append (list name count)))
      (xlib:close-display display))))
