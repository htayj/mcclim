;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) copyright 1998-2001 by Michael McDonald <mikemac@mikemac.com>
;;;  (c) copyright 2000 by Iban Hatchondo <hatchond@emi.u-bordeaux.fr>
;;;  (c) copyright 2000 by Julien Boninfante <boninfan@emi.u-bordeaux.fr>
;;;  (c) copyright 2001 by Lionel Salabartan <salabart@emi.u-bordeaux.fr>
;;;  (c) copyright 2001 by Arnaud Rouanet <rouanet@emi.u-bordeaux.fr>
;;;  (c) copyright 2001-2002, 2014 by Robert Strandh <robert.strandh@gmail.com>
;;;  (c) copyright 2002-2003 by Gilbert Baumann <unk6@rz.uni-karlsruhe.de>
;;;  (c) copyright 2020 by Daniel Kochmański <daniel@turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; Implementation of the 29.2 Basic Pane Construction protocol.
;;;

(in-package #:clim-internals)

;; For each of the builtin CLIM gadgets there is an abstract gadget class and
;; at least one "concrete" subclass which can be chosen by the frame
;; manager. The CLIM 2.0 spec names one concrete class for each abstract
;; class. Frame managers need a mechanism to look up these concrete
;; classes. The current practice of the CLX backend is to search for classes
;; of various names based on the name of the abstract class. This mostly works
;; as all but two of the specified concrete class names can be produced by
;; appending "-PANE" to the abstract class name. The classes GENERIC-LIST-PANE
;; and GENERIC-OPTION-PANE break this convention.

;; I've extended the CLX frame manager to additionally search the property
;; list of the pane class name when searching for a concrete pane class. The
;; function below can be used where needed to place the concrete class name
;; where it needs to go.

;; This could be easily extended to allow mappings for specific backends..

(defun define-abstract-pane-mapping (abstract-class-name concrete-class-name)
  (setf (get abstract-class-name 'concrete-pane-class-name)
        concrete-class-name))

(defgeneric find-concrete-pane-class (pane-realizer pane-type &optional errorp)
  (:documentation "Resolves abstract pane type PANE-TYPE to a concrete
pane class. Methods defined in backends should specialize on the
PANE-REALIZER argument. When the PANE-TYPE can't be resolved NIL is
returned or error is signaled depending on the argument ERRORP.")
  (:method ((realizer t) pane-type &optional (errorp t))
    ;; Default method tries to resolve the abstract pane type
    ;; PANE-TYPE as specified by a convention mentioned in the
    ;; spec. Function is a little complicated because we preserve old
    ;; semantics adding rules to the class name resolution. Resolution
    ;; works as follows:
    ;;
    ;; 1. Abstract mapping always takes a priority. When it exists we
    ;;    don't look further.
    ;; 2. When the symbol is in clim/climi/keyword package:
    ;;    - look for a class `climi::{SYMBOL-NAME}-pane'
    ;;    - look for a class `climi::{SYMBOL-NAME}'
    ;; 3. Otherwise find a class named by the symbol.
    (check-type pane-type symbol)
    (flet ((try-mapped (symbol)
             (when-let ((mapped (get symbol 'concrete-pane-class-name)))
               (return-from find-concrete-pane-class
                 (find-class mapped errorp)))))
      (try-mapped pane-type)
      (if (let ((symbol-package (symbol-package pane-type)))
            (or (eql symbol-package (find-package '#:clim))
                (eql symbol-package (find-package '#:climi))
                (eql symbol-package (find-package '#:keyword))))
          (let* ((symbol-name (symbol-name pane-type))
                 (clim-symbol (find-symbol symbol-name '#:climi)))
            (try-mapped clim-symbol)
            (let* ((proper-name   (concatenate 'string symbol-name (string '#:-pane)))
                   (proper-symbol (find-symbol proper-name '#:climi)))
              (try-mapped proper-symbol)
              (or (and proper-symbol (find-class proper-symbol nil))
                  (and clim-symbol   (find-class clim-symbol   nil))
                  (when errorp
                    (error "Concrete class for a pane ~s not found." pane-type)))))
          (find-class pane-type errorp)))))

(defvar *pane-realizer* nil)

(defun make-pane (type &rest args)
  (apply #'make-pane-1 (or *pane-realizer*
                           (frame-manager *application-frame*))
         *application-frame* type args))

(defconstant +clim-pane-wrapper-initargs+
  '(:label :label-alignment :scroll-bars :borders))

(defconstant +space-requirement-initargs+
  '(:width :min-width :max-width :height :min-height :max-height))

(defun separate-clim-pane-initargs (initargs)
  ;; If all wrapper initargs are _not_ a cons then the user space requirement
  ;; options belong to the outermost container of the stream. Otherwise the
  ;; user space requirement options belong to the inner pane and it is
  ;; possible to set space requirements of containers using the cdr of the
  ;; value, for example :SCROLL-BARS '(:VERTICAL 300). -- jd 2023-02-03
  (loop with any-wrapper-p = nil
        with complex-size-p = nil
        for (key value) on initargs by #'cddr
        if (and (member key +space-requirement-initargs+ :test #'eq)
                (not (eq value :compute)))
          nconc (list key value) into space-options
        else if (member key +clim-pane-wrapper-initargs+)
               nconc (list key value) into wrapper-options
               and do (when (member key '(:borders :label :scroll-bars))
                        (when value
                          (setf any-wrapper-p t))
                        (when (consp value)
                          (setf complex-size-p t)))
        else
          nconc (list key value) into pane-options
        finally
           (return
             (if (or (not any-wrapper-p) complex-size-p)
                 (values (append pane-options space-options) wrapper-options '())
                 (values pane-options wrapper-options space-options)))))

;;; Default is "no wrapper".
(defun wrap-clim-pane (wrapped-pane user-space-requirements
                       &key borders
                            label
                            (label-alignment :top)
                            scroll-bars)
  (let ((pane wrapped-pane))
    (when scroll-bars
      (setf pane (make-pane 'viewport-pane :contents (list pane)))
      (setf pane (apply #'make-pane 'scroller-pane
                        :contents (list pane)
                        (append
                         ;; From the Franz manual if :scroll-bars is a cons the
                         ;; car is treated as the non-cons argument and the cdr
                         ;; is a list of keyword argument pairs to be used as
                         ;; options of the scroller-pane.
                         (if (consp scroll-bars)
                             `(:scroll-bars ,@scroll-bars)
                             `(:scroll-bars ,scroll-bars))
                         (when (and user-space-requirements
                                    (not (or label borders)))
                           user-space-requirements)))))
    (when label
      (setf pane (apply #'make-pane 'label-pane
                        :contents (list pane)
                        (append
                         (if (consp label)
                             `(:label ,@label :label-alignment ,label-alignment)
                             `(:label ,label  :label-alignment ,label-alignment))
                         (when (and user-space-requirements (not borders))
                           user-space-requirements)))))
    (when borders
      (setf pane (apply #'make-pane 'outlined-pane
                        :contents (list pane)
                        (append
                         (if (consp borders)
                             `(:thickness ,@borders)
                             `(:thickness ,(if (numberp borders) borders 1)))
                         user-space-requirements))))
    (values pane wrapped-pane)))

(defun make-clim-pane (type &rest options)
  (multiple-value-bind (pane-options wrapper-options wrapper-space-options)
      (separate-clim-pane-initargs options)
    (let ((pane (apply #'make-pane type pane-options)))
      (apply #'wrap-clim-pane pane wrapper-space-options wrapper-options))))

(defmethod pane-needs-redisplay ((pane pane))
  (let ((do-redisplay (pane-redisplay-needed pane)))
    (values do-redisplay
            (and do-redisplay (not (eq do-redisplay :no-clear))))))

(defmethod (setf pane-needs-redisplay) (value (pane pane))
  (setf (pane-displayed-ahead-p pane) nil)
  (setf (pane-redisplay-needed pane) value))

(defmethod window-clear ((pane pane))
  nil)

(defclass basic-pane (sheet-parent-mixin ;mirrored-sheet-mixin
                      ;; UX mixins
                      always-repaint-background-mixin
                      mouse-wheel-scroll-mixin
                      permanent-medium-sheet-output-mixin
                      immediate-repainting-mixin
                      standard-sheet-input-mixin
                      sheet-transformation-mixin
                      layout-protocol-mixin
                      standard-space-requirement-options-mixin
                      pane
                      basic-sheet)
  ((name              :initarg :name
                      :accessor pane-name
                      :initform nil)
   ;; Context
   (port              :initarg :port)
   (manager           :initarg :manager)
   (frame             :initarg :frame
                      :initform *application-frame*
                      :reader pane-frame)
   ;; Drawing defaults
   (pane-foreground   :initarg :foreground :initform nil
                      :documentation "The option of the pane, or NIL.")
   (pane-background   :initarg :background :initform nil
                      :documentation "The option of the pane, or NIL.")
   (pane-text-style   :initarg :text-style :initform nil
                      :type (or null text-style)
                      :documentation "The option of the pane, or NIL.")
   (adopted-colors    :accessor pane-adopted-colors :initform nil
                      :documentation "The values of PANE-COLORS that the medium got last. A new
list each time.")
   (adopted-text-style :accessor pane-adopted-text-style :initform nil)
   ;; Display state
   (redisplay-needed  :accessor pane-redisplay-needed
                      :initarg :redisplay-needed :initform nil)
   (displayed-ahead :accessor pane-displayed-ahead-p :initform nil
                    :documentation "Whether the next display is already in the output history.")
   (awaits-layout :accessor pane-awaits-layout-p :initform nil
                  :documentation "Whether the pane is kept for a later layout of its frame.
Output to it is recorded and not drawn.")))

(defgeneric pane-default-colors (pane)
  (:documentation "Return the foreground and the background of a PANE when neither the program
nor the frame gives them.")
  (:method ((pane basic-pane))
    (values +black+ *3d-normal-color*)))

(defgeneric pane-default-text-style (pane)
  (:method ((pane basic-pane))
    *default-text-style*))

(defgeneric pane-popup-panes (pane)
  (:documentation "The panes that PANE shows in a window of their own, open or not.")
  (:method (pane)
    (declare (ignore pane))
    '()))

(defgeneric frame-drawing-colors (frame)
  (:documentation "Return the foreground and the background that FRAME gives to its panes, or NIL
for what it does not give.")
  (:method (frame)
    (declare (ignore frame))
    (values nil nil)))

(defgeneric frame-drawing-text-style (frame)
  (:method (frame)
    (declare (ignore frame))
    nil))

(defgeneric pane-frame-colors (pane)
  (:documentation "Return the foreground and the background that PANE takes from its frame. A
gadget that keeps its own colors takes none.")
  (:method ((pane basic-pane))
    (frame-drawing-colors (pane-frame pane))))

(defun same-color-p (ink other)
  (or (eql ink other)
      (and (typep ink 'color) (typep other 'color)
           (equalp (multiple-value-list (color-rgb ink))
                   (multiple-value-list (color-rgb other))))))

(defun distinct-ink (ink ground)
  "INK, or black or white when it cannot be seen on GROUND."
  (cond ((not (same-color-p ink ground)) ink)
        ((< (color-luminosity ground) 1/2) +white+)
        (t +black+)))

(defun color-luminosity (color)
  (multiple-value-bind (red green blue) (color-rgb color)
    (+ (* 0.299 red) (* 0.587 green) (* 0.114 blue))))

(defun pane-colors (pane)
  "Return the foreground and the background of PANE. The two come from one source: a pane that
gives one of them does not take the other from its frame. The third value is true when the
background comes from the frame."
  (with-slots ((foreground pane-foreground) (background pane-background)) pane
    (flet ((complete (foreground background frame-background-p)
             (multiple-value-bind (default-foreground default-background)
                 (pane-default-colors pane)
               (values (or foreground default-foreground)
                       (or background default-background)
                       frame-background-p))))
      (if (or foreground background)
          (complete foreground background nil)
          (multiple-value-bind (foreground background) (pane-frame-colors pane)
            (complete foreground background (and background t)))))))

(defmethod pane-foreground ((pane basic-pane))
  (nth-value 0 (pane-colors pane)))

(defmethod pane-background ((pane basic-pane))
  (nth-value 1 (pane-colors pane)))

(defmethod pane-text-style ((pane basic-pane))
  (let ((own-style (slot-value pane 'pane-text-style))
        (frame-style (frame-drawing-text-style (pane-frame pane))))
    (cond ((null frame-style)
           (or own-style (pane-default-text-style pane)))
          (own-style
           (merge-text-styles own-style frame-style))
          (t
           (merge-text-styles frame-style (pane-default-text-style pane))))))

;;; XXX this is for code ported from other CLIM implementations that seem to
;;; allow text-style being passed as a cons. -- jd 2022-09-16
(defmethod initialize-instance :before ((obj basic-pane) &key text-style)
  (check-type text-style (or null text-style)))

(defmethod sheet-medium-port ((pane basic-pane))
  (or (call-next-method)
      (and (pane-awaits-layout-p pane)
           (port (pane-frame pane)))))

(defgeneric adopt-colors (pane foreground background)
  (:documentation "Let the medium of PANE draw with new colors.")
  (:method ((pane basic-pane) foreground background)
    (when (sheet-grafted-p pane)
      (setf (medium-foreground pane) foreground
            (medium-background pane) background))))

;;; Several processes can change what a pane draws with. None waits for another one here, since
;;; methods on ADOPT-COLORS can do anything. Instead each looks at the pane again after it has
;;; written to the medium, so what is written last is what the pane has.

(defun update-pane-colors (pane &key again)
  "Let PANE draw with its present colors if they have changed, or in any case when AGAIN is true.
Return true if it did."
  (loop with written = (if again nil (pane-adopted-colors pane))
        for changed-p = nil then t
        for colors = (multiple-value-list (pane-colors pane))
        until (equal colors written)
        do (adopt-colors pane (first colors) (second colors))
           (setf (pane-adopted-colors pane) colors
                 written colors)
        finally (return changed-p)))

(defun update-pane-text-style (pane)
  (loop with written = (pane-adopted-text-style pane)
        for changed-p = nil then t
        for text-style = (pane-text-style pane)
        until (eql text-style written)
        do (adopt-text-style pane text-style)
           (setf (pane-adopted-text-style pane) text-style
                 written text-style)
        finally (return changed-p)))

(defmethod initialize-instance :after ((pane basic-pane) &key)
  (setf (pane-adopted-colors pane) (multiple-value-list (pane-colors pane))
        (pane-adopted-text-style pane) (pane-text-style pane)))

(defun call-with-pane-drawing-change (function panes)
  "Call FUNCTION, which changes what panes draw with, and show the difference. PANES is a
function that returns them afterwards."
  (multiple-value-prog1 (funcall function)
    ;; A repaint holds the lock of the window. Methods on ADOPT-COLORS and ADOPT-TEXT-STYLE
    ;; can wait for other processes, so all of them run before the first repaint.
    (let* ((panes (funcall panes))
           (colored (remove-if-not #'update-pane-colors panes))
           (styled (remove-if-not #'update-pane-text-style panes)))
      (mapc #'forget-text-measures styled)
      (dolist (pane colored)
        (when (sheet-grafted-p pane)
          (dispatch-repaint pane +everywhere+)))
      (mapc #'note-pane-contents-changed styled))))

(defmethod (setf pane-foreground) (ink (pane basic-pane))
  (call-with-pane-drawing-change
   (lambda () (setf (slot-value pane 'pane-foreground) ink))
   (lambda () (list pane))))

(defmethod (setf pane-background) (ink (pane basic-pane))
  (call-with-pane-drawing-change
   (lambda () (setf (slot-value pane 'pane-background) ink))
   (lambda () (list pane))))

(defmethod adopt-text-style ((pane basic-pane) text-style)
  (when (sheet-grafted-p pane)
    (setf (medium-text-style pane) text-style)))

(defmethod (setf pane-text-style) (text-style (pane basic-pane))
  (let ((new-style (and text-style (parse-text-style text-style))))
    (call-with-pane-drawing-change
     (lambda () (setf (slot-value pane 'pane-text-style) new-style))
     (lambda () (list pane))))
  text-style)

(defmethod print-object ((object basic-pane) stream)
  (print-unreadable-object (object stream :type t :identity t)
    (prin1 (pane-name object) stream)))

(defmethod engraft-medium :after (medium port (pane basic-pane))
  (declare (ignore port))
  ;; implements 29.2.2, last sentence.
  (loop for colors = (multiple-value-list (pane-colors pane))
        for text-style = (pane-text-style pane)
        do (setf (medium-foreground medium) (first colors)
                 (medium-background medium) (second colors)
                 (medium-text-style medium) text-style)
        until (and (equal colors (multiple-value-list (pane-colors pane)))
                   (eql text-style (pane-text-style pane)))))

(defvar *outer-error-output* nil
  "What *ERROR-OUTPUT* was before the window of a frame took its place.")

(defun error-output-outside ()
  "The stream for errors that no window shows, because it waits or its port is gone."
  (if (extended-output-stream-p *error-output*)
      (or *outer-error-output* *error-output*)
      *error-output*))

(defun error-output-beside (pane)
  "The stream for errors while PANE is displayed or painted. Text in PANE itself would have to
be painted too, and could fail in the same way."
  (if (and *outer-error-output* (eq *error-output* pane))
      *outer-error-output*
      *error-output*))

(defmethod handle-repaint :around ((sheet basic-pane) region)
  (declare (ignore region))
  ;; Another process can have set new colors that the medium does not have yet.
  (when (update-pane-colors sheet)
    (dispatch-repaint sheet +everywhere+))
  (with-sheet-medium (medium sheet)
    (let ((colors (pane-adopted-colors sheet)))
      (multiple-value-prog1
          (letf (((medium-foreground medium) (first colors))
                 ((medium-background medium) (second colors)))
            (let ((*error-output* (error-output-beside sheet)))
              (call-next-method)))
        ;; If the medium got other colors meanwhile, LETF has brought back the old ones.
        (unless (eq colors (pane-adopted-colors sheet))
          (update-pane-colors sheet :again t))))))
