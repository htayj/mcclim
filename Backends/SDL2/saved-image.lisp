(in-package #:mcclim-sdl2)

(defun sdl2-port-prototype ()
  (let ((class (find-class 'sdl2-port)))
    (when (sb-mop:class-finalized-p class)
      (sb-mop:class-prototype class))))

(defun restore-event-types ()
  ;; SDL_RegisterEvents belongs to the new process. Keep the application's
  ;; registrations too, in their original order, but not the old event data.
  (let ((names (sort (alx:hash-table-keys sdl2::*user-event-codes*) #'<
                     :key (lambda (name) (gethash name sdl2::*user-event-codes*)))))
    (clrhash sdl2::*user-event-types*)
    (clrhash sdl2::*user-event-codes*)
    (clrhash sdl2::*user-events*)
    (mapc #'sdl2:register-user-event-type names)))

(defun restore-sdl2-state ()
  ;; CL-SDL2 allocates this atomic in foreign memory when it is loaded, even
  ;; if nobody has opened a port. Do not read or free the saved address.
  (setf sdl2::*user-event-id* (plus-c:c-let ((counter sdl2-ffi:sdl-atomic-t))
                                (setf (counter :value) 0)
                                counter)
        sdl2::*wakeup-event* nil
        sdl2::*lisp-message-event* nil
        sdl2::*the-main-thread* nil
        sdl2::*main-thread* nil
        sdl2::*main-thread-channel* nil
        sdl2::*event-loop* nil
        *initialized-p* nil
        *x11-display* nil
        *text-owners* '()
        *other-error-handler* nil
        *half-quit-p* nil
        *connection-lost-p* nil
        *process-exits-p* nil)
  (alx:when-let ((port (sdl2-port-prototype)))
    (setf (main-thread port) nil)
    (clrhash (slot-value port 'sdl2->manager)))
  (restore-event-types))

(defun prepare-sdl2-for-save ()
  (let ((port (sdl2-port-prototype)))
    (when (or *initialized-p* (and port (sdl2-clients port)))
      (error "Close all SDL2 ports before saving the Lisp image.")))
  ;; An application hook may open a window immediately. The port logs its
  ;; first request, so log4cl must also have replaced its saved console.
  (let ((hooks (remove 'restore-sdl2-state sb-ext:*init-hooks*)))
    (setf sb-ext:*init-hooks*
          (if (member 'log4cl-impl::init-hook hooks)
              (list* 'log4cl-impl::init-hook 'restore-sdl2-state
                     (remove 'log4cl-impl::init-hook hooks))
              (cons 'restore-sdl2-state hooks)))))

(pushnew 'prepare-sdl2-for-save sb-ext:*save-hooks*)
