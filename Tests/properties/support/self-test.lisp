(cl:in-package #:clim-properties)

(5am:def-suite :mcclim.property-fixtures
  :description "Run only by the self-tests, because some of these fail.")

(5am:in-suite :mcclim.properties.self-test)

(defparameter *self-test-seed* 20261223)

(defun failure-text (failure)
  (with-output-to-string (*standard-output*)
    (report-failure failure)))

(defun replay-condition (failure)
  "The condition that escapes from REPLAY with the values FAILURE prints."
  (handler-case
      (let ((*standard-output* (make-broadcast-stream)))
        (replay (property-name (failure-property failure))
                :seed (failure-seed failure) :trial (failure-trial failure)
                :size (failure-size failure))
        nil)
    (trapped-condition (condition) condition)))

(defun check-reported-and-replayed (failure)
  (5am:is (search (format nil "PROPERTY-FAILED ~(~A~) seed=~D trial=~D size=~D"
                          (property-name (failure-property failure))
                          (failure-seed failure) (failure-trial failure)
                          (failure-size failure))
                  (failure-text failure)))
  (let ((condition (replay-condition failure)))
    (5am:is-true condition)
    (5am:is (equal (failure-kind failure) (condition-kind condition)))))

;;; Generators

(defparameter *domain-trials* 1000)

(defun find-domain-escape (name domain seed)
  "Draw from the generator NAME and shrink each value twice, with a test that
always fails and with one that fails at random. Return the first value outside
DOMAIN with its trial."
  (let ((generator (funcall name)))
    (dotimes (trial *domain-trials*)
      (let* ((*size* (+ 2 (mod trial 29)))
             (*list-size* (trial-list-size :light *size*))
             (*random-state* (trial-random-state seed name trial)))
        (flet ((check (value)
                 (unless (funcall domain value)
                   (return-from find-domain-escape (list trial (copy-tree value))))))
          (check (generate generator))
          (check (shrink generator (lambda (value)
                                     (check value)
                                     (zerop (random 2)))))
          (check (shrink generator (lambda (value)
                                     (check value)
                                     nil))))))))

(5am:test self-test.generators-stay-in-domain
  (let ((seed (or *run-seed* (default-seed))))
    (loop for (name domain) in *generators*
          for escape = (find-domain-escape name domain seed)
          do (5am:is (null escape) "~S with seed ~D left its domain at trial ~D: ~S"
                     name seed (first escape) (second escape)))))

(5am:test self-test.nested-generators-shrink
  (let ((generator (generator (map #'list (map #'1+ (gen-natural)) (gen-boolean)))))
    (let ((*size* 1000))
      (generate generator))
    (5am:is (equal '(1 nil) (shrink generator (constantly nil))))
    (5am:is (equal '(1 nil) (check-it:cached-value generator)))))

(defproperty self-test.descriptors-realize
    ((point (gen-point)) (rectangle (gen-rectangle)) (line (gen-line))
     (polygon (gen-simple-polygon)) (polyline (gen-polyline)) (ellipse (gen-ellipse))
     (transformation (gen-transformation)))
    (:suite :mcclim.properties.self-test)
  (holds (pointp (realize point)))
  (holds (rectanglep (realize rectangle)))
  (holds (or (linep (realize line)) (region-equal (realize line) +nowhere+)))
  (holds (polygonp (realize polygon)))
  (holds (polylinep (realize polyline)))
  (holds (ellipsep (realize ellipse)))
  (holds (transformationp (realize transformation))))

;;; Seeds

(defproperty self-test.varied-descriptors
    ((region (gen-region-expr)) (scene (gen-scene)) (numbers (list (integer))))
    (:suite nil :cost :stateful)
  (values region scene numbers))

(defun trial-descriptors (property seed trials)
  (loop with generator = (funcall (property-make-generator property))
        for trial in trials
        collect (generate-descriptors
                 property generator
                 (trial-random-state seed (property-name property) trial)
                 (trial-size property (find-budget :quick) trial))))

(5am:test self-test.same-seed-same-descriptors
  (let* ((property (find-property 'self-test.varied-descriptors))
         (trials (alexandria:iota 50))
         (forward (trial-descriptors property *self-test-seed* trials))
         (backward (trial-descriptors property *self-test-seed* (reverse trials))))
    (5am:is (equal forward (reverse backward)))
    (5am:is (= 50 (length (remove-duplicates forward :test #'equal))))
    (5am:is (not (equal forward (trial-descriptors property (1+ *self-test-seed*)
                                                   trials))))))

(5am:test self-test.descriptors-print-readably
  (loop for descriptors in (trial-descriptors
                            (find-property 'self-test.varied-descriptors)
                            *self-test-seed* (alexandria:iota 50))
        do (5am:is (equal descriptors
                          (with-descriptor-syntax
                            (read-from-string (prin1-to-string descriptors)))))))

;;; Traps

(define-condition serious-but-not-an-error (serious-condition)
  ((number :initarg :number)))

(defun exhaust-stack (n)
  (1+ (exhaust-stack (1+ n))))

(defproperty self-test.times-out ((n (integer))) (:suite nil)
  (sleep (+ 60 (abs n))))

(defproperty self-test.spins ((n (integer))) (:suite nil)
  (loop (setf n (logxor n 1))))

(defproperty self-test.signals-serious-condition ((n (integer))) (:suite nil)
  (error 'serious-but-not-an-error :number n))

(defproperty self-test.exhausts-stack ((n (integer))) (:suite nil)
  (exhaust-stack n))

(5am:test self-test.trapped-conditions
  (loop for (name type wall-seconds) in '((self-test.times-out sb-ext:timeout 1/2)
                                          (self-test.spins sb-ext:timeout 300)
                                          (self-test.signals-serious-condition
                                           serious-but-not-an-error 300)
                                          (self-test.exhausts-stack
                                           storage-condition 300))
        do (let* ((*wall-seconds* wall-seconds)
                  (*minimum-seconds* 1/4)
                  (*shrink-seconds* 1/2)
                  (outcome (check-property name :seed *self-test-seed*
                                                :budget (brief-budget 10 1/4)))
                  (failure (outcome-failure outcome)))
             (5am:is (eq :failed (outcome-status outcome)))
             (5am:is (subtypep (first (failure-kind failure)) type))
             (check-reported-and-replayed failure))))

(defun brief-budget (trials time-cap)
  (make-budget :name :brief :trials trials :max-size 10 :time-cap time-cap))

(defun burn-cpu (seconds)
  (loop with end = (+ (cpu-now) seconds)
        while (< (cpu-now) end)))

(defproperty self-test.sleeps-past-its-cap ((n (integer))) (:suite nil)
  (sleep 3/4)
  (holds (integerp n)))

(5am:test self-test.waiting-is-not-stuck
  (let* ((*minimum-seconds* 1/2)
         (outcome (check-property 'self-test.sleeps-past-its-cap
                                  :seed *self-test-seed*
                                  :budget (brief-budget 2 1/2))))
    (5am:is (eq :passed (outcome-status outcome)))
    (5am:is (= 2 (outcome-trials outcome)))))

(defproperty self-test.burns-cpu ((n (integer))) (:suite nil)
  (burn-cpu 1/20)
  (holds (integerp n)))

(defproperty self-test.burns-cpu-and-fails ((n (integer))) (:suite nil)
  (burn-cpu 1/20)
  (holds (not (integerp n))))

(5am:test self-test.used-up-cap-leaves-the-minimum
  (let ((*shrink-seconds* 1/50)
        (brief (brief-budget 10 1/50)))
    (5am:is (eq :passed (outcome-status
                         (check-property 'self-test.burns-cpu
                                         :seed *self-test-seed* :budget brief))))
    (let ((failure (outcome-failure
                    (check-property 'self-test.burns-cpu-and-fails
                                    :seed *self-test-seed* :budget brief))))
      (5am:is (eq 'property-violation (first (failure-kind failure))))
      (5am:is (equal "shrinking stopped at its limit" (failure-note failure)))
      (check-reported-and-replayed failure))))

;;; Properties that are false on purpose, with the descriptors they shrink to

(defun off-by-one-add (a b)
  (if (> a 6) (+ a b 1) (+ a b)))

(defproperty self-test.addition-is-off-by-one ((a (integer)) (b (integer))) (:suite nil)
  (holds (= (+ a b) (off-by-one-add a b))))

(defproperty self-test.lists-are-short ((list (list (integer)))) (:suite nil)
  (holds (< (length list) 5)))

(defvar *unlucky-descriptors* nil)

(defproperty self-test.trial-37-signals
    ((a (gen-integer-in 0 1000000)) (b (gen-integer-in 0 1000000)))
    (:suite nil)
  (when (equal (list a b) *unlucky-descriptors*)
    (error "Trial 37 signals.")))

(5am:test self-test.false-properties-shrink-and-replay
  (let ((*unlucky-descriptors*
          (first (trial-descriptors (find-property 'self-test.trial-37-signals)
                                    *self-test-seed* '(37)))))
    (loop for (name minimal) in `((self-test.addition-is-off-by-one (7 0))
                                  (self-test.lists-are-short ((0 0 0 0 0)))
                                  (self-test.trial-37-signals ,*unlucky-descriptors*))
          for outcome = (check-property name :seed *self-test-seed* :budget :quick)
          for failure = (outcome-failure outcome)
          do (5am:is (eq :failed (outcome-status outcome)))
             (5am:is (equal minimal (failure-shrunk failure)))
             (check-reported-and-replayed failure)
             (when (eq name 'self-test.trial-37-signals)
               (5am:is (= 37 (failure-trial failure)))))))

;;; HOLDS, DISCARD and CLASSIFY

(defproperty self-test.handles-its-violation ((n (integer))) (:suite nil)
  (ignore-errors (holds (/= n n))))

(defproperty self-test.discards-most ((n (gen-integer-in 0 99))) (:suite nil)
  (unless (zerop n) (discard)))

(defproperty self-test.classifies ((n (gen-integer-in 0 9))) (:suite nil)
  (when (< n 5) (discard))
  (classify (if (evenp n) :even :odd)))

(defproperty self-test.mutates-its-descriptor ((list (list (integer)))) (:suite nil)
  (when list
    (setf (first list) :mutated)
    (holds (null list))))

(5am:test self-test.body-operators
  (flet ((check (name)
           (check-property name :seed *self-test-seed* :budget :quick)))
    (5am:is (eq 'property-violation
                (first (failure-kind (outcome-failure
                                      (check 'self-test.handles-its-violation))))))
    (5am:is (equal '(:generator-too-narrow)
                   (failure-kind (outcome-failure (check 'self-test.discards-most)))))
    (let* ((outcome (check 'self-test.classifies))
           (classes (outcome-classes outcome)))
      (5am:is (eq :passed (outcome-status outcome)))
      (5am:is (= 100 (outcome-trials outcome) (reduce #'+ classes :key #'cdr)))
      (5am:is (plusp (outcome-discards outcome)))
      (5am:is (null (set-exclusive-or '(:even :odd) (mapcar #'car classes)))))
    (5am:is (equal '((0)) (failure-shrunk
                           (outcome-failure (check 'self-test.mutates-its-descriptor)))))))

(5am:test self-test.violation-shows-values
  (let ((x 3))
    (handler-case (holds (= x 4) "x was ~D" x)
      (property-violation (condition)
        (5am:is (equal '((x 3)) (violation-arguments condition)))
        (5am:is (search "x was 3" (princ-to-string condition)))))))

;;; Known failures and pinned counterexamples

(defproperty self-test.fixture-known-failure ((n (integer)))
    (:suite :mcclim.property-fixtures :known-failure "rejects 1000")
  (holds (/= n 1000)))

(define-regression self-test.fixture-known-failure.pin-1
  self-test.fixture-known-failure 1000)

(defproperty self-test.fixture-unexpected-success ((n (integer)))
    (:suite :mcclim.property-fixtures :known-failure "none, it passes")
  (holds (= n n)))

(defproperty self-test.fixture-fixed ((n (integer))) (:suite :mcclim.property-fixtures)
  (holds (/= n 1000)))

(defproperty self-test.fixture-skipped ((n (integer)))
    (:suite :mcclim.property-fixtures
     :skip-when (when *self-test-seed* "always skipped"))
  (holds (/= n n)))

(5am:test self-test.skipped-properties
  (let ((results (let ((*standard-output* (make-broadcast-stream))
                       (5am:*test-dribble* (make-broadcast-stream)))
                   (5am:run 'self-test.fixture-skipped))))
    (5am:is (= 1 (length results)))
    (5am:is (= 1 (length (nth-value 2 (5am:results-status results)))))))

(define-regression self-test.fixture-fixed.pin-1 self-test.fixture-fixed 1000)
(define-regression self-test.fixture-fixed.pin-2 self-test.fixture-fixed 999)

(5am:test self-test.known-failures-and-regressions
  (loop for (name passes) in '((self-test.fixture-known-failure t)
                               (self-test.fixture-known-failure.pin-1 t)
                               (self-test.fixture-unexpected-success nil)
                               (self-test.fixture-fixed t)
                               (self-test.fixture-fixed.pin-1 nil)
                               (self-test.fixture-fixed.pin-2 t))
        for passed = (let ((*standard-output* (make-broadcast-stream))
                           (5am:*test-dribble* (make-broadcast-stream)))
                       (5am:results-status (5am:run name)))
        do (5am:is (eq passes passed)
                   "~S should ~:[fail~;pass~]" name passes)))

;;; Planted defects

(declaim (notinline clamp-to-ten))
(defun clamp-to-ten (n)
  (min n 10))

(defgeneric describe-number (n)
  (:method ((n real)) (list :real))
  (:method ((n integer)) (cons :integer (call-next-method))))

(defproperty self-test.clamped-numbers ((n (gen-integer-in -50 50)))
    (:suite :mcclim.properties.self-test)
  (holds (<= (clamp-to-ten n) 10)))

(defproperty self-test.described-integers ((n (integer)))
    (:suite :mcclim.properties.self-test)
  (holds (equal '(:integer :real) (describe-number n))))

(define-planted-defect self-test.clamp-to-eleven
    (:suite :mcclim.properties.self-test :function clamp-to-ten)
  (lambda (n) (if (> n 10) (1+ (call-original n)) (call-original n))))

(define-planted-defect self-test.describe-without-integer
    (:suite :mcclim.properties.self-test :method (describe-number (integer)))
  (lambda (n) (rest (call-original n))))

(define-regression self-test.clamped-numbers.eleven self-test.clamped-numbers 11)
(define-regression self-test.described-integers.zero self-test.described-integers 0)

(5am:test self-test.shares-make-up-the-planted-defects
  (let ((defects '(a b c d e f g)))
    (5am:is (equal defects (planted-share defects nil)))
    (loop for count from 1 to 7
          for shares = (loop for index from 1 to count
                             collect (planted-share defects (format nil "~D/~D" index count)))
          do (5am:is (equal defects (sort (reduce #'append shares) #'string<)))
             (5am:is (notany #'null shares)))
    (dolist (share '("0/2" "3/2" "2" "a/2"))
      (5am:signals error (planted-share defects share)))))

(5am:test self-test.planted-runs-name-what-they-leave-out
  (let ((suites '(:mcclim.property-fixtures)))
    (let ((*self-test-seed* 1))
      (5am:is (equal '((self-test.fixture-skipped "always skipped"))
                     (left-out-properties (append suites suites)))))
    (let ((*self-test-seed* nil))
      (5am:is (equal '() (left-out-properties suites))))))

(5am:test self-test.planted-defects-need-a-pin
  (let ((defect (find-planted-defect 'self-test.clamp-to-eleven))
        (property (find-property 'self-test.clamped-numbers)))
    (loop for (pinned properties . expected) in `((11 (,property) t t)
                                                  (10 (,property) nil t)
                                                  (11 () t nil)
                                                  (10 () nil nil))
          for results = (let ((*standard-output* (make-broadcast-stream)))
                          (multiple-value-list
                           (check-planted-defect defect (list (list property pinned))
                                                 properties *self-test-seed*)))
          do (5am:is (equal expected results)))
    (5am:is (find 11 (sound-pins :mcclim.properties.self-test) :key #'second))
    (5am:is-false (find 1000 (sound-pins :mcclim.property-fixtures) :key #'second))))

(5am:test self-test.no-planted-defect-is-stale
  (loop for defect being the hash-values of *planted-defects*
        for reason = (stale-defect-reason defect)
        do (5am:is (null reason) "~(~A~) is stale: ~A" (planted-defect-name defect) reason)))

(5am:test self-test.stand-ins-take-what-they-replace
  (loop for (accepted given fits-p) in '(((a b) (a b) t)
                                         ((a b) (a b c) nil)
                                         ((a b c) (a b) nil)
                                         ((a b) (a &optional b) nil)
                                         ((a &optional b) (a b) t)
                                         ((&rest all) (a b &key c) t)
                                         ((a &rest all) (a b &key c) t)
                                         ((a) (a &rest all) nil)
                                         ((a &key b) (a &key b) t)
                                         ((a &key b) (a &key b c) nil)
                                         ((a &key b) (a &key ((:b d))) t)
                                         ((a &key b &allow-other-keys) (a &key b c) t)
                                         ((a &key b) (a &key b &allow-other-keys) nil)
                                         ((a &key b) (a c &key b) nil))
        do (5am:is (eq fits-p (null (arguments-that-do-not-fit accepted given)))
                   "~S for calls of ~S" accepted given))
  (loop for (lambda-list arguments fits-p) in '(((a b) (1 2) t)
                                                ((a b) (1) nil)
                                                ((a &optional b) (1 2 3) nil)
                                                ((a &key b) (1 :b 2) t)
                                                ((a &key b) (1 :c 2) nil)
                                                ((a &key b) (1 :c 2 :allow-other-keys t) t)
                                                ((a &rest all) (1 2 3) t))
        do (5am:is (eq fits-p (null (call-that-does-not-fit
                                     (multiple-value-list (argument-range lambda-list))
                                     arguments)))
                   "~S called with ~S" lambda-list arguments)))

(5am:test self-test.a-stale-defect-catches-nothing
  (let* ((clamp (find-planted-defect 'self-test.clamp-to-eleven))
         (property (find-property 'self-test.clamped-numbers))
         (pins (list (list property 11))))
    (dolist (make-replacement (list (lambda (original)
                                      (declare (ignore original))
                                      (lambda () 11))
                                    (lambda (original)
                                      (lambda (&rest arguments)
                                        (declare (ignore arguments))
                                        (funcall original)))
                                    (lambda (original)
                                      (declare (ignore original))
                                      (lambda (n)
                                        (error 'sb-int:simple-program-error
                                               :format-control "odd number of arguments: ~D"
                                               :format-arguments (list n))))))
      (let ((stale (make-planted-defect :name (planted-defect-name clamp)
                                        :suite (planted-defect-suite clamp)
                                        :function (planted-defect-function clamp)
                                        :make-replacement make-replacement)))
        (unwind-protect
             (progn
               (register-planted-defect stale)
               (let* ((caught t)
                      (output (with-output-to-string (*standard-output*)
                                (setf caught (check-planted-defect stale pins (list property)
                                                                   *self-test-seed*)))))
                 (5am:is (null caught))
                 (5am:is (search "PLANTED-STALE" output))))
          (register-planted-defect clamp))))))

(5am:test self-test.planted-defects-install-and-restore
  (let ((function #'clamp-to-ten)
        (method (find-designated-method '(describe-number (integer)))))
    (flet ((status (name)
             (outcome-status (check-property name :seed *self-test-seed* :budget :quick)))
           (check-restored ()
             (5am:is (eq function #'clamp-to-ten))
             (5am:is (eq method (find-designated-method '(describe-number (integer)))))
             (5am:is (equal '(:integer :real) (describe-number 1)))))
      (with-planted-defect (self-test.clamp-to-eleven)
        (5am:is (eq :failed (status 'self-test.clamped-numbers))))
      (check-restored)
      (with-planted-defect (self-test.describe-without-integer)
        (5am:is (eq :failed (status 'self-test.described-integers))))
      (check-restored)
      (dolist (name '(self-test.clamp-to-eleven self-test.describe-without-integer))
        (5am:signals property-violation
          (call-with-planted-defect name (lambda ()
                                           (holds (= 10 (clamp-to-ten 11)))
                                           (holds (equal '(:integer :real)
                                                         (describe-number 1))))))
        (check-restored))
      (5am:is (eq :passed (status 'self-test.clamped-numbers)))
      (5am:is (eq :passed (status 'self-test.described-integers))))))

(defun main-for-replay (name &key (seed *self-test-seed*) (trial 0) (size 2))
  "What MAIN returns when a replay is asked for, or the condition that escapes from it."
  (let* ((variables '("MCCLIM_PROPERTY_REPLAY" "MCCLIM_PROPERTY_DEFECT"))
         (values (mapcar #'uiop:getenv variables)))
    (unwind-protect
         (let ((*standard-output* (make-broadcast-stream)))
           (setf (uiop:getenv (first variables))
                 (format nil "~A:~D:~D:~D" name seed trial size)
                 (uiop:getenv (second variables)) "")
           (handler-case (main)
             (trapped-condition (condition) condition)))
      (loop for variable in variables
            for value in values
            do (setf (uiop:getenv variable) (or value ""))))))

(5am:test self-test.a-failing-replay-is-no-success
  "scripts/properties exits with 0 only if MAIN returns true."
  (5am:is (eq t (main-for-replay 'self-test.clamped-numbers)))
  (let ((failure (outcome-failure
                  (check-property 'self-test.addition-is-off-by-one
                                  :seed *self-test-seed* :budget :quick))))
    (5am:is (typep (main-for-replay (property-name (failure-property failure))
                                    :seed (failure-seed failure)
                                    :trial (failure-trial failure)
                                    :size (failure-size failure))
                   'trapped-condition))))

;;; Raster images

(5am:test self-test.raster-images
  (let* ((scene '(:scene ((:draw-rectangle (:rect 8 8 16 16) t (:rgb 1 0 0)
                           (:line-style 1 :butt :miter nil)))
                  nil nil))
         (image (render-scene scene))
         (moved (render-scene (list :scene (second scene) '(:tr 1 0 0 1 1 0) nil)))
         (clipped (render-scene (list :scene (second scene) nil '(:rect 0 0 16 64)))))
    (5am:is (= +canvas-size+ (image-width image) (image-height image)))
    (5am:is (= (ink-pixel +red+) (pixel image 15 15)))
    (5am:is (= (ink-pixel +white+) (pixel image 40 15) (pixel clipped 20 15)))
    (5am:is (= (ink-pixel +red+) (pixel clipped 12 15)))
    (5am:is-true (images-equal image (render-scene scene)))
    (5am:is-false (images-equal image moved))
    (5am:is (= 32 (image-diff-count image moved)))))

(defproperty self-test.scenes-render ((scene (gen-scene)))
    (:suite :mcclim.properties.self-test :cost :heavy)
  (holds (= +canvas-size+ (image-width (render-scene scene)))))
