(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.histories
  :in :mcclim.ledger)

(define-application-frame history-frame ()
  ()
  (:panes (canvas :interactor :scroll-bars nil :width 400 :height 100))
  (:layouts (default canvas)))

(define-application-frame history-without-interactor-frame ()
  ()
  (:panes (canvas :application :scroll-bars nil :width 400 :height 100))
  (:layouts (default canvas)))

(define-presentation-type history-word () :inherit-from 'string :history t)

(defparameter *history-keys*
  '((:kill-word #\d :meta) (:kill-line #\k :control) (:yank #\y :control)
    (:yank-next #\y :meta) (:previous #\p :meta) (:next #\n :meta)
    (:start #\a :control) (:end #\e :control)))

(defun history-gesture (sheet key)
  (if (characterp key)
      (make-instance 'key-press-event :sheet sheet :key-character key
                                      :key-name (intern (string (char-upcase key)) '#:keyword)
                                      :modifier-state 0)
      (destructuring-bind (character modifier) (rest (assoc key *history-keys*))
        (make-instance 'key-press-event
                       :sheet sheet :key-character character
                       :key-name (intern (string (char-upcase character)) '#:keyword)
                       :modifier-state (make-modifier-state modifier)))))

(defun history-input (pane type &rest keys)
  "Type the strings and commands of KEYS and Return, and return what ACCEPT read."
  (window-clear pane)
  (stream-clear-input pane)
  (dolist (key keys)
    (if (stringp key)
        (map nil (lambda (character)
                   (climi::stream-append-gesture pane (history-gesture pane character)))
             key)
        (climi::stream-append-gesture pane (history-gesture pane key))))
  (climi::stream-append-gesture pane (history-gesture pane #\Return))
  (within-seconds (10)
    (nth-value 0 (accept type :stream pane :prompt nil))))

(defmacro with-history-pane ((pane) &body body)
  (alexandria:with-gensyms (frame)
    `(with-ledger-frame (,frame 'history-frame)
       (let ((,pane (find-pane-named ,frame 'canvas))
             (climi::*killring-uses-clipboard* nil))
         ,@body))))

(test ledger.histories.kill-and-yank
  "Yank inserts the newest kill, and yank-next puts the one before it in its place."
  (with-history-pane (pane)
    (flet ((typed (&rest keys) (apply #'history-input pane 'string keys)))
      (is (string= "one one" (typed "one" :start :kill-line :yank " " :yank)))
      (is (string= "two" (typed "two" :start :kill-line :yank)))
      (is (string= "one" (typed "two" :start :kill-line :yank :yank-next)))
      (is (string= "x" (typed "x" :yank-next))))))

(test ledger.histories.kills-in-a-row
  "Kills one after another make one element, and a kill after another command a new one."
  (with-history-pane (pane)
    (flet ((typed (&rest keys) (apply #'history-input pane 'string keys)))
      (is (string= "one two" (typed "one two" :start :kill-word :kill-word :yank)))
      (is (string= " twoone" (typed "one two" :start :kill-word :end :yank)))
      (is (string= " two" (typed "one two" :start :kill-word :end :start :kill-line :yank))))))

(test ledger.histories.kills-are-shared
  "What is killed in one pane is yanked in another one."
  (with-history-pane (pane)
    (history-input pane 'string "shared" :start :kill-line))
  (with-history-pane (pane)
    (is (string= "shared" (history-input pane 'string :yank)))))

(test ledger.histories.previous-input
  "Every type keeps its input, and the line that was being typed is not lost."
  (with-history-pane (pane)
    (flet ((typed (&rest keys) (apply #'history-input pane 'history-word keys)))
      (is (string= "one" (typed "one")))
      (is (string= "two" (typed "two")))
      (is (string= "two" (typed :previous)))
      (is (string= "one" (typed :previous :previous)))
      (is (string= "two" (typed :previous :previous)))
      (is (string= "one" (typed :previous :previous :previous :next)))
      (is (string= "new" (typed "new" :previous :next)))
      (is (string= "x" (typed "x" :next))))))

(test ledger.histories.oldest-input
  "There is nothing before the oldest input, and what was made of a line is kept."
  (with-history-pane (pane)
    (flet ((typed (&rest keys) (apply #'history-input pane 'history-word keys)))
      (typed "one")
      (typed "two")
      (is (string= "one" (typed :previous :previous :previous :previous))))
    (flet ((typed (&rest keys) (apply #'history-input pane 'history-word keys)))
      (typed "three")
      (is (string= "threex" (typed :previous "x" :previous :next))))))

(test ledger.histories.no-repeated-input
  "Input that is the same as the last one is kept once."
  (with-history-pane (pane)
    (flet ((typed (&rest keys) (apply #'history-input pane 'history-word keys)))
      (typed "one")
      (typed "two")
      (typed "two")
      (is (string= "one" (typed :previous :previous))))))

(test ledger.histories.by-frame-and-type
  "The history belongs to the frame and to the type."
  (with-history-pane (pane)
    (history-input pane 'history-word "one")
    (let ((history (climi::presentation-type-history 'history-word)))
      (is (eq history (climi::presentation-type-history 'history-word)))
      (is (not (eq history (climi::presentation-type-history 'integer))))))
  (with-history-pane (pane)
    (is (string= "x" (history-input pane 'history-word "x" :previous)))))

(test ledger.histories.without-interactor
  "A frame without an interactor keeps no input."
  (with-ledger-frame (frame 'history-without-interactor-frame)
    (declare (ignore frame))
    (is (null (climi::presentation-type-history 'history-word)))))

(defun filled-history (elements &rest options)
  "A history of integers that were pushed in the order of ELEMENTS."
  (let ((history (apply #'make-presentation-type-history 'integer options)))
    (dolist (element elements history)
      (push-history-element
       history (make-presentation-history-element :object element :type 'integer)))))

(test ledger.histories.do-history-elements
  "The options stand beside the variables."
  (let ((history (filled-history '(1 2 3)))
        (seen '()))
    (do-history-elements (history element index :index 2 :cutoff-length 2)
      (push (list (presentation-history-element-object element) index) seen))
    (is (equal '((1 2) (2 1)) seen))))

(defun history-objects (history &rest options)
  (let ((objects '()))
    (apply #'climi::map-over-history
           (lambda (element index)
             (push (list (presentation-history-element-object element) index) objects))
           history options)
    (reverse objects)))

(test ledger.histories.elements
  "The newest element comes first, the same one is not repeated, and old ones are dropped."
  (let ((history (filled-history '(1 2 3 3))))
    (is (= 3 (history-length history)))
    (is (= 40 (history-maximum-length history)))
    (is (equal '((3 0) (2 1) (1 2)) (history-objects history)))
    (is (equal '((2 1) (1 2) (3 0)) (history-objects history :index 2)))
    (is (equal '((3 0) (2 1)) (history-objects history :cutoff-length 2)))
    (is (null (history-element history 3)))
    (is (= 1 (presentation-history-element-object (history-element history 3 t))))
    (setf (history-maximum-length history) 2)
    (is (equal '((3 0) (2 1)) (history-objects history)))
    (is (= 3 (presentation-history-element-object (pop-history-element history))))
    (reset-history history)
    (is (zerop (history-length history)))
    (is (null (history-top-element history)))
    (is (null (yank-from-history history)))))

(test ledger.histories.yanking
  "Yank-next goes to older elements and round, and a push starts again at the newest."
  (let ((history (filled-history '(1 2 3))))
    (flet ((object (element)
             (and element (presentation-history-element-object element))))
      (is (equal '(3 2 1 3) (list (object (yank-from-history history))
                                  (object (yank-next-from-history history))
                                  (object (yank-next-from-history history))
                                  (object (yank-next-from-history history)))))
      (is (= 2 (object (yank-from-history history :index 2))))
      (is (= 1 (object (yank-next-from-history history))))
      (is (= 1 (object (yank-from-history history))))
      (is (= 3 (object (yank-from-history history :index 1))))
      (is (= 1 (object (yank-from-history history))))
      (push-history-element
       history (make-presentation-history-element :object 4 :type 'integer))
      (is (= 4 (object (yank-from-history history))))
      (signals error (yank-from-history history :index 0)))
    (is (null (yank-next-from-history (filled-history '(1)))))))

(test ledger.histories.names-and-printing
  (is (string= "integer" (climi::history-name (filled-history '()))))
  (is (string= "Foo" (climi::history-name (filled-history '() :history-name "Foo"))))
  (flet ((printed (history element)
           (with-output-to-string (stream)
             (print-history-element history element stream))))
    (let ((history (filled-history '(17))))
      (is (string= "17" (printed history (history-top-element history)))))
    (is (string= "short" (printed climi::*kill-ring* "short")))
    (is (string= (format nil "~A...~A" (make-string 30 :initial-element #\a)
                         (make-string 30 :initial-element #\b))
                 (printed climi::*kill-ring*
                          (concatenate 'string (make-string 50 :initial-element #\a)
                                       (make-string 50 :initial-element #\b)))))))

(test ledger.histories.program-and-user
  "What a program pushes on the kill ring is yanked, and typed input can be used again."
  (with-history-pane (pane)
    (push-history-element climi::*kill-ring* "pushed")
    (is (string= "pushed" (history-input pane 'string :yank)))
    (history-input pane 'history-word "one")
    (let ((history (climi::presentation-type-history 'history-word)))
      (is (equal "one" (presentation-history-element-object
                        (history-top-element history))))
      (push-history-element
       history (make-presentation-history-element :object "two" :type 'history-word))
      (is (string= "two" (history-input pane 'history-word :previous))))))

(test ledger.histories.processes
  "Processes that use one history at the same time lose nothing and break nothing."
  (let ((all (make-instance 'climi::kill-ring-history :maximum-length nil))
        (short (make-instance 'climi::kill-ring-history :maximum-length 5))
        (failures '()))
    (flet ((work (character)
             (lambda ()
               (handler-case
                   (dotimes (index 2000)
                     (climi::add-kill all (format nil "~A~D" character index) nil)
                     (climi::add-kill short (string character) (and (oddp index) :back))
                     (yank-next-from-history short)
                     (when (zerop (mod index 50))
                       (pop-history-element short)))
                 (error (condition) (push condition failures))))))
      (within-seconds (30)
        (mapc #'bt:join-thread
              (list (bt:make-thread (work #\a)) (bt:make-thread (work #\b))))))
    (is (null failures))
    (is (= 4000 (history-length all)))
    (is (<= (history-length short) 5))
    (is (every #'stringp (climi::history-elements short)))))

(test ledger.histories.killed-objects
  "Objects that are not input are yanked as their printed text."
  (with-history-pane (pane)
    (let ((*kill-ring* (make-instance 'climi::kill-ring-history)))
      (push-history-element *kill-ring* (vector #\a 17 'foo #\b))
      (is (string-equal "a17foob" (history-input pane 'string :yank)))
      (push-history-element *kill-ring* "text")
      (is (string-equal "a17foob" (history-input pane 'string :yank :yank-next)))
      (is (string-equal "a17foob" (history-input pane 'string :yank)))
      (is (string= "text" (history-input pane 'string :yank :yank-next))))))

(test ledger.histories.provide-default
  "Without input the newest object that was accepted is the default."
  (with-history-pane (pane)
    (history-input pane 'history-word "one")
    (climi::stream-append-gesture pane (history-gesture pane #\Return))
    (is (string= "one" (within-seconds (10)
                         (nth-value 0 (accept 'history-word :stream pane :prompt nil
                                                            :provide-default t)))))))
