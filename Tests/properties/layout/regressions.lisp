(cl:in-package #:clim-properties)

(define-regression layout.compose.table.pin-1 layout.compose.table
  (:table 0 0 :left :top
   ((:leaf 0 0 0 0 0 0)) ((:leaf 0 0 0 0 0 0) (:leaf 0 0 1 0 0 0))))

(define-regression layout.compose.table.pin-2 layout.compose.table
  (:table 0 0 :left :top
   ((:leaf 9 9 9 0 0 0) (:leaf 0 0 0 0 0 0)) ((:leaf 0 0 0 0 0 0) (:leaf 9 9 9 0 0 0))))

(define-regression layout.compose.box-without-panes.pin-1 layout.compose.box-without-panes
  (:hbox 1 :left :top (:fill)))

(define-regression layout.compose.box-without-panes.pin-2 layout.compose.box-without-panes
  (:hbox 1 :left :top (:gap 1)))

(define-regression layout.compose.gap-keeps-minor.pin-1 layout.compose.gap-keeps-minor
  (:hbox 0 :left :top (:leaf 0 0 0 0 0 1) (:gap 0)))

(define-regression layout.scroller.compose-repeatable.pin-1 layout.scroller.compose-repeatable
  (:scroller 0 0 (:scroller 0 0 (:leaf 0 0 0 0 0 0))))

(define-regression layout.scroller.resize-restores.pin-1 layout.scroller.resize-restores
  (:scroller 0 0 (:scroller 0 0 (:leaf 0 0 0 0 0 0))) 0 65)

(define-regression layout.options.unsupplied-limits.pin-1 layout.options.unsupplied-limits 0 0)

(define-regression layout.options.relative-limits.pin-1 layout.options.relative-limits 0 0 0)

(define-regression layout.options.change-both-spacings.pin-1
    layout.options.change-both-spacings
  (:hbox 0 :left :top (:leaf 0 0 0 0 0 0) (:leaf 0 0 0 0 0 0)) 1)

(define-regression layout.allocate.fill-deficit.pin-1 layout.allocate.fill-deficit
  (:vbox 0 :left :top (:leaf 0 0 0 0 0 0) (:fill) (:leaf 0 0 0 0 1 1)) 0 0)

(define-regression layout.allocate.fill-gives-way.pin-1 layout.allocate.fill-gives-way
  :hrack 0 (:leaf 1 1 1 0 0 0) 0 0)

(define-regression layout.allocate.fixed-content.pin-1 layout.allocate.fixed-content
  :hbox 0 (:leaf 2 2 2 0 0 0))

(define-regression layout.allocate.grid-spacing.pin-1 layout.allocate.grid-spacing
  (:grid 0 1 :left :top ((:leaf 0 0 0 0 0 0)) ((:leaf 0 0 0 0 0 0))) 0 0)

(define-regression layout.frame.history-in-grid.pin-1 layout.frame.history-in-grid
  (:grid 0 0 :left :top
   ((:hbox 0 :left :top (:leaf 0 0 0 0 0 0)))
   ((:hbox 0 :left :top (:leaf 0 0 0 0 0 0))
    (:hbox 0 :left :top (:leaf 0 0 0 0 0 0) (:leaf 1 1 1 0 0 0))))
  ((:change 0 (:leaf 0 0 :fill 0 0 0))))

(define-regression layout.restraining.inside-follows.pin-1 layout.restraining.inside-follows
  (:hbox 0 :left :top (:leaf 0 0 0 0 0 0)) 0 (:leaf 0 0 0 1 1 1))

(define-regression layout.work.resize-linear.pin-1 layout.work.resize-linear
  (:spacing 1 :left :top
   (:spacing 1 :left :top
    (:spacing 1 :left :top
     (:spacing 1 :left :top
      (:spacing 1 :left :top
       (:spacing 1 :left :top
        (:spacing 1 :left :top (:leaf 0 0 0 0 0 1)))))))))

(define-regression layout.batch.resize-frame.pin-1 layout.batch.resize-frame
  (:hbox 0 :left :top (:leaf 1 1 1 1 1 1) (:leaf 2 2 2 2 2 2))
  ((0 (:leaf 30 30 30 20 20 20)) (1 (:leaf 5 5 5 7 7 7)) (0 (:leaf 9 9 9 8 8 8))))

(define-regression layout.batch.keep-frame-size.pin-1 layout.batch.keep-frame-size
  (:spacing 0 :left :top
   (:hbox 0 :left :top
    (:hbox 0 :left :top (:leaf 0 0 0 0 0 0))
    (:hbox 0 :left :top (:share 1/2 (:leaf 0 0 0 0 0 0)))))
  ((0 (:leaf 0 0 0 0 0 0)) (1 (:leaf 0 0 0 0 0 0))))

(define-regression layout.select.uses-new-requirement.pin-1 layout.select.uses-new-requirement
  (:spacing 0 :left :top (:leaf 0 0 0 0 0 0))
  (:spacing 0 :left :top (:restraining (:leaf 0 1 1 0 0 0))))

(define-regression layout.select.keeps-frame-size.pin-1 layout.select.keeps-frame-size
  (:spacing 0 :left :top (:bboard 0 0 (:leaf 0 0 0 0 0 0)))
  (:restraining (:hbox 0 :left :top (:leaf 0 0 0 0 0 0))) 1 1)

(define-regression layout.select.layouts-survive-disown.pin-1
    layout.select.layouts-survive-disown
  (:leaf 0 0 0 0 0 0))

(define-regression layout.state.disowned-not-enabled.pin-1 layout.state.disowned-not-enabled
  :enable nil)

(define-regression layout.state.disowned-not-enabled.pin-2 layout.state.disowned-not-enabled
  :disable nil)

(define-regression layout.state.adopt-twice.pin-1 layout.state.adopt-twice :disabled)

(define-regression layout.state.transfer-preserves.pin-1 layout.state.transfer-preserves :enabled)

(define-regression layout.frame.drag-through-a-wrapper.pin-1
    layout.frame.drag-through-a-wrapper 17 23)

(define-regression layout.window.help-keeps-the-stream-and-values.pin-1
    layout.window.help-keeps-the-stream-and-values 100 75)

(define-regression layout.stream-pane.preedit-tracks-composition.pin-1
    layout.stream-pane.preedit-tracks-composition ("a" "ab" "" "b"))

(define-regression layout.gadget.scroll-endpoints-call-the-right-client.pin-1
    layout.gadget.scroll-endpoints-call-the-right-client (:top :bottom))

(define-regression layout.frame.resize-restores.pin-1 layout.frame.resize-restores
  (:restraining (:hbox 0 :left :top (:fill) (:fixed 1 (:leaf 0 0 0 0 0 0)))) 2 0)

(define-regression layout.frame.resize-restores.pin-2 layout.frame.resize-restores
  (:restraining (:vbox 0 :left :top (:fill) (:leaf 0 0 0 0 0 0))) 0 1)

(define-regression layout.frame.history-in-scroller.pin-1 layout.frame.history-in-scroller
  (:hbox 0 :left :top (:leaf 0 0 0 0 0 0)) ())

(define-regression layout.frame.history.pin-1 layout.frame.history
  (:table 0 0 :left :top
   ((:hbox 0 :left :top (:leaf 0 0 0 0 0 0) (:leaf 0 6 6 0 0 0)))
   ((:table 0 0 :left :top ((:leaf 0 0 0 0 0 0)))
    (:hbox 0 :left :top (:share 1/2 (:leaf 0 0 0 0 0 0)) (:leaf 6 6 6 0 0 0))))
  ((:change 0 (:leaf 0 1 1 0 0 0))))

(define-regression layout.scroller.shows-negative-contents.pin-1
    layout.scroller.shows-negative-contents
  1 0 1 1 nil)

(define-regression layout.text-gadget.follows-the-frame.pin-1
    layout.text-gadget.follows-the-frame
  :text-field 1 0 nil)

(define-regression layout.text-gadget.follows-the-frame.pin-2
    layout.text-gadget.follows-the-frame
  :text-editor 0 1 nil)

(define-regression layout.allocate.fill-deficit.allocation-ignores-maximum
    layout.allocate.fill-deficit
    (:vbox 0 :left :top (:stretch (:leaf 0 0 0 0 0 0))) 0 1/8)

(define-regression layout.allocate.tree.horizontal-box-sums-heights
    layout.allocate.tree
    (:restraining
     (:hbox 0 :left :top
      (:hbox 0 :left :top (:leaf 0 0 0 0 0 0) (:leaf 0 0 0 1 1 1) (:leaf 0 0 0 1 1 1)))) 0 0)

(define-regression layout.compose.after-change.vertical-spacing-once-less
    layout.compose.after-change
    (:vbox 1 :left :top (:leaf 0 0 0 0 0 0) (:spacing 0 :left :top (:leaf 0 0 0 0 0 0))) 0
    (:leaf 0 0 0 0 0 0))

(define-regression layout.stream-pane.only-compute-follows-the-output.no-size-given
    layout.stream-pane.only-compute-follows-the-output (nil nil) (nil nil) 250 30 20)

(define-regression layout.stream-pane.only-compute-follows-the-output.limited
    layout.stream-pane.only-compute-follows-the-output (:compute 40) (:compute nil) 30 30 20)

(define-regression layout.stream-pane.panes-that-share-a-scroller-grow.higher-than-the-window
    layout.stream-pane.panes-that-share-a-scroller-grow (500 400) (50 60))

(define-regression layout.open.window-has-the-size-of-the-output.wider-than-at-first
    layout.open.window-has-the-size-of-the-output 250 180 nil)

(define-regression layout.open.second-call-replaces-the-first.wider-than-at-first
    layout.open.second-call-replaces-the-first 250 :no-clear)

(define-regression layout.open.window-fits-on-the-screen.fixed-pane-below-a-higher-one
    layout.open.window-fits-on-the-screen 800 below nil 0)

(define-regression layout.open.display-is-like-any-other.panes-in-a-small-window
    layout.open.display-is-like-any-other 1 191 "")

(define-regression layout.open.frame-is-left-before-its-window-opens.exit-in-an-adopted-frame
    layout.open.frame-is-left-before-its-window-opens :frame-exit t wide t)

(define-regression layout.open.frame-is-left-before-its-window-opens.restart-without-clearing
    layout.open.frame-is-left-before-its-window-opens :outer-restart t tall :no-clear)

(define-regression layout.open.top-level-restart-opens-the-window.without-clearing
    layout.open.top-level-restart-opens-the-window nil wide :no-clear)

(define-regression layout.open.display-is-like-any-other.lower-than-its-margins
    layout.open.display-is-like-any-other 101 1 "")

(define-regression layout.setter.label.pin-1 layout.setter.label
  :row (push-button :label "a") ((push-button :label "b")) ("abcabcabcabc" "abcabc") 0 nil)

(define-regression layout.setter.label.pin-2 layout.setter.label
  :column (toggle-button :label "abcabc") ((push-button :label "b" :width 30)) ("abc" "a") 0 t)

(define-regression layout.setter.text-style.pin-1 layout.setter.text-style
  :row (list-pane :items ("ab" "cdefg" "h") :value "h") ((push-button :label "abc"))
  ((:fix :roman 14) (:serif :bold 9)) 0 nil)

(define-regression layout.setter.gadget-setting.active layout.setter.gadget-setting
  :active 0 0 (0 1) :row () nil)

(define-regression layout.setter.gadget-setting.inactive-toggle-button
  layout.setter.gadget-setting :active 1 0 (0 5) :row () nil)

(define-regression layout.setter.gadget-setting.inactive-slider
  layout.setter.gadget-setting :active 2 0 (0 1) :row () nil)

(define-regression layout.setter.gadget-setting.inactive-list-pane
  layout.setter.gadget-setting :active 3 0 (0 1) :row () t)

(define-regression layout.setter.gadget-setting.slider layout.setter.gadget-setting
  :orientation 0 0 (0 1) :row ((push-button :label "abc")) nil)

(define-regression layout.setter.gadget-setting.radio-box layout.setter.gadget-setting
  :orientation 2 0 (0 1) :column ((push-button :label "abc")) t)

(define-regression layout.setter.gadget-setting.edge-rounded-to-two-floats
  layout.setter.gadget-setting
  :orientation 20 14 (0 5) :column
  ((toggle-button :label "abc" :value t) (push-button :label "abc")) nil)

(define-regression layout.setter.gadget-setting.alignment layout.setter.gadget-setting
  :alignment 0 0 (1 2) :row () nil)

(define-regression layout.setter.gadget-setting.indicator layout.setter.gadget-setting
  :indicator-type 0 0 (0 1) :row () nil)

(define-regression layout.setter.gadget-setting.columns layout.setter.gadget-setting
  :columns 0 0 (1 2) :row ((push-button :label "abc")) nil)

(define-regression layout.setter.gadget-setting.lines layout.setter.gadget-setting
  :lines 0 0 (1 2) :column ((push-button :label "abc")) nil)

(define-regression layout.setter.same-gadget-setting.active layout.setter.same-gadget-setting
  :active 0 0)

(define-regression layout.setter.same-gadget-setting.alignment
  layout.setter.same-gadget-setting :alignment 0 1)

(define-regression layout.setter.editable.pin-1 layout.setter.editable
  (text-field :value "abc") () t nil)

(define-regression layout.setter.stream-text-style.pin-1 layout.setter.stream-text-style
  ((:write :frame) (:set :new 12) (:write :frame) (:write :new)))

(define-regression layout.setter.stream-text-style.pin-2 layout.setter.stream-text-style
  ((:style 8 ((:set :new 12) (:write :frame) (:write :new))) (:write :frame)))

(define-regression layout.setter.stream-text-style.pin-3 layout.setter.stream-text-style
  ((:ink nil ((:set :new 12) (:write :frame))) (:write :frame)))

(define-regression layout.setter.stream-text-style.pin-4 layout.setter.stream-text-style
  ((:style 10 ((:record nil ((:set :frame 12) (:write :frame))) (:write :frame))) (:write :frame)))

(define-regression layout.gadget.creation-calls-no-callback.pin-1
    layout.gadget.creation-calls-no-callback
  (:text-field :value "one") nil)

(define-regression layout.dialog.fields-are-displayed-again.pin-1
    layout.dialog.fields-are-displayed-again
  :list :string t 1 ((:plain 1)))

(define-regression layout.dialog.fields-are-displayed-again.pin-2
    layout.dialog.fields-are-displayed-again
  :list :string nil 1 ((:plain 1)))

(define-regression layout.dialog.fields-keep-their-records.pin-1
    layout.dialog.fields-keep-their-records
  :list 1)

(define-regression layout.run.frame-is-closed-when-its-top-level-returns.pin-1
    layout.run.frame-is-closed-when-its-top-level-returns
  :enabled (:frame-exit :close-button :error))

(define-regression layout.run.frame-is-closed-when-its-top-level-returns.pin-2
    layout.run.frame-is-closed-when-its-top-level-returns
  :shrunk (:abort :frame-exit))

(define-regression layout.run.one-of-two-processes-runs-the-frame.pin-1
    layout.run.one-of-two-processes-runs-the-frame
  :enabled)

(define-regression layout.run.second-call-returns-at-once.pin-1
    layout.run.second-call-returns-at-once
  :disowned t)

(define-regression layout.run.second-call-returns-at-once.pin-2
    layout.run.second-call-returns-at-once
  :disabled nil)

(define-regression layout.run.frame-of-a-dead-process-runs-again.pin-1
    layout.run.frame-of-a-dead-process-runs-again
  :disabled)

(define-regression layout.colors.order.options-of-the-frame layout.colors.order
  (((push-button :label "abc") nil nil nil) ((title-pane :title-string "abc") nil nil nil)
   ((label-pane :label "abc") nil nil nil))
  (#.+white+ #.+black+ (:fix :bold 14)))

(define-regression layout.colors.order.initargs-of-a-class-are-given layout.colors.order
  (((own-color-pane :label "abc") nil nil nil) ((push-button :label "abc") nil #.+red+ nil)
   ((push-button :label "abc") nil nil nil))
  (#.+white+ #.+black+ nil))

(define-regression layout.colors.nested-panes-ask-themselves-and-the-frame.around
    layout.colors.nested-panes-ask-themselves-and-the-frame
  (((vrack-pane) #.+white+ #.+red+ nil) ((spacing-pane :thickness 2) nil nil nil))
  ((push-button :label "abc") nil nil nil) (#.+black+ #.+green+ (:fix :bold 14)) nil)

(define-regression layout.colors.nested-panes-ask-themselves-and-the-frame.while-it-runs
    layout.colors.nested-panes-ask-themselves-and-the-frame
  (((outlined-pane :thickness 2) nil nil nil))
  ((label-pane :label "abc") nil nil nil) (#.+white+ #.+red+ (:fix :bold 14)) t)

(define-regression layout.colors.menus-follow-their-frame.of-the-frame
    layout.colors.menus-follow-their-frame
  (#.+white+ #.+black+ nil) (#.+red+ #.+green+ (:fix :bold 14)) nil nil)

(define-regression layout.colors.menus-follow-their-frame.own
    layout.colors.menus-follow-their-frame
  (#.+white+ #.+black+ nil) (nil nil nil) #.+red+ #.+green+)

(define-regression layout.colors.texts-are-visible.white-field
    layout.colors.texts-are-visible
  (((text-field :value "abc") nil nil nil) ((list-pane :items ("ab" "h") :value "h") nil nil nil)
   ((push-button :label "abc") nil nil nil))
  (#.+white+ #.+black+ nil) 2)

(define-regression layout.colors.texts-are-visible.selected-item
    layout.colors.texts-are-visible
  (((list-pane :items ("ab" "h") :value "h") #.+white+ #.+royalblue4+ nil)
   ((push-button :label "abc") nil nil nil) ((push-button :label "abc") nil nil nil))
  (nil nil nil) 2)

(define-regression layout.colors.setters-show-at-once.absent-panes
    layout.colors.setters-show-at-once
  (((application-pane :display-function display-color-text) nil nil nil)
   ((push-button :label "abc") nil nil nil) ((push-button :label "abc") nil nil nil))
  (nil nil nil) (#.+white+ #.+black+ (:fix :bold 14)) t nil)

(define-regression layout.colors.setters-show-at-once.present-panes
    layout.colors.setters-show-at-once
  (((application-pane :display-function display-color-text) nil nil nil)
   ((push-button :label "abc") nil nil nil) ((push-button :label "abc") nil nil nil))
  (nil nil nil) (#.+white+ #.+black+ nil) nil nil)

(define-regression layout.colors.setters-show-at-once.reinitialized
    layout.colors.setters-show-at-once
  (((application-pane :display-function display-color-text) nil nil nil)
   ((push-button :label "abc") nil nil nil) ((push-button :label "abc") nil nil nil))
  (nil nil nil) (#.+white+ #.+black+ nil) nil t)

(define-regression layout.colors.dialogs-take-them-from-the-calling-frame.pin
    layout.colors.dialogs-take-them-from-the-calling-frame
  (((push-button :label "abc") nil nil nil) ((push-button :label "abc") nil nil nil)
   ((push-button :label "abc") nil nil nil))
  (nil nil nil) (#.+white+ #.+black+ nil))

(define-regression layout.colors.recorded-output-follows-the-setter.written-before-and-between
    layout.colors.recorded-output-follows-the-setter
  ((:write nil) (:color #.+red+) (:write nil) (:write #.+green+) (:color #.+blue+)) nil)

(define-regression layout.colors.recorded-output-follows-the-setter.of-the-frame
    layout.colors.recorded-output-follows-the-setter
  ((:write nil) (:color #.+red+) (:write nil) (:write #.+green+) (:color #.+blue+)) t)

(define-regression layout.colors.a-body-has-a-medium-like-a-new-one.colors-of-the-program
    layout.colors.a-body-has-a-medium-like-a-new-one
  ((:body nil) (:medium-foreground #.+red+) (:medium-background #.+blue+) (:body nil)))

(define-regression layout.colors.a-body-has-a-medium-like-a-new-one.in-an-unrecorded-body
    layout.colors.a-body-has-a-medium-like-a-new-one
  ((:unrecorded t) (:default-style (:fix :bold 20)) (:ink #.+red+) (:body nil)))

(define-regression layout.colors.our-recording-media-are-copied.pane
  layout.colors.our-recording-media-are-copied application-pane)

(define-regression layout.colors.our-recording-media-are-copied.document
  layout.colors.our-recording-media-are-copied :ps)

(define-regression layout.colors.a-medium-of-a-program-is-made-for-each-body.one-body
    layout.colors.a-medium-of-a-program-is-made-for-each-body
  (nil))

(define-regression layout.colors.a-medium-of-a-program-is-made-for-each-body.in-another-one
    layout.colors.a-medium-of-a-program-is-made-for-each-body
  (t nil))

(define-regression layout.colors.a-body-has-a-medium-like-a-new-one.setter-in-a-body
    layout.colors.a-body-has-a-medium-like-a-new-one
  ((:body nil) (:pane-foreground #.+red+) (:body nil) (:frame-foreground #.+green+) (:body nil)))

(define-regression layout.colors.a-body-has-a-medium-like-a-new-one.bound-style
    layout.colors.a-body-has-a-medium-like-a-new-one
  ((:body nil) (:bound-style (:fix :bold 14))
   (:pane-style (:serif :roman 20)) (:move 3) (:clip 5) (:body t)))

(define-regression layout.colors.panes-without-a-frame-answer.pin
    layout.colors.panes-without-a-frame-answer
  climi::push-button-pane)

(define-regression layout.colors.accessors-of-a-program-are-its-own.pin
    layout.colors.accessors-of-a-program-are-its-own
  #.+red+ (:fix :bold 14))

(define-regression layout.colors.initargs-of-a-program-reach-the-panes-too.pin
    layout.colors.initargs-of-a-program-reach-the-panes-too
  #.+red+ #.+black+)

(define-regression layout.colors.inactive-texts-are-visible.white-on-black
    layout.colors.inactive-texts-are-visible
  (((push-button :label "abc") nil nil nil) ((scroll-bar :min-value 0 :max-value 9 :value 3 :thumb-size 3 :orientation :vertical) nil nil nil)
   ((slider :value 3 :min-value 0 :max-value 9 :show-value-p t :label "abc") nil nil nil))
  (#.+white+ #.+black+ nil))

(define-regression layout.colors.edges-are-shades-of-the-background.active
    layout.colors.edges-are-shades-of-the-background
  (((push-button :label "abc") nil nil nil) ((scroll-bar :min-value 0 :max-value 9 :value 3 :thumb-size 3 :orientation :vertical) nil nil nil)
   ((slider :value 3 :min-value 0 :max-value 9 :show-value-p t :label "abc") nil nil nil))
  #.+white+ #.+royalblue4+ t)

(define-regression layout.colors.edges-are-shades-of-the-background.inactive
    layout.colors.edges-are-shades-of-the-background
  (((push-button :label "abc") nil nil nil) ((scroll-bar :min-value 0 :max-value 9 :value 3 :thumb-size 3 :orientation :vertical) nil nil nil)
   ((slider :value 3 :min-value 0 :max-value 9 :show-value-p t :label "abc") nil nil nil))
  #.+white+ #.+royalblue4+ nil)

(define-regression layout.colors.usual-grey-gives-the-usual-picture.pin
    layout.colors.usual-grey-gives-the-usual-picture
  (((push-button :label "abc") nil nil nil) ((scroll-bar :min-value 0 :max-value 9 :value 3 :thumb-size 3 :orientation :vertical) nil nil nil)
   ((slider :value 3 :min-value 0 :max-value 9 :show-value-p t :label "abc") nil nil nil))
  nil)

(define-regression layout.colors.borders-follow-the-frame.pin
    layout.colors.borders-follow-the-frame
  #.+white+ #.+royalblue4+)

(define-regression layout.colors.shades-by-the-source-of-the-background.own-color-of-the-frame
    layout.colors.shades-by-the-source-of-the-background
  #.+red+ #.+red+ nil)

(define-regression layout.colors.the-last-setter-wins.setter
    layout.colors.the-last-setter-wins
  #.+white+ #.+red+ #.+black+ :setter)

(define-regression layout.colors.the-last-setter-wins.repaint
    layout.colors.the-last-setter-wins
  #.+white+ #.+red+ #.+black+ :repaint)

(define-regression layout.colors.the-last-setter-wins.update
    layout.colors.the-last-setter-wins
  #.+white+ #.+red+ #.+black+ :update)

(define-regression layout.colors.hidden-panes-of-dialogs-follow.pin
    layout.colors.hidden-panes-of-dialogs-follow
  (nil nil nil) (#.+white+ #.+black+ (:fix :bold 14)) nil)

(define-regression layout.colors.hidden-panes-of-dialogs-follow.shown-before
    layout.colors.hidden-panes-of-dialogs-follow
  (nil #.+blue+ nil) (nil #.+green+ (:fix :bold 20)) t)

(define-regression layout.colors.media-of-other-processes-follow.nothing-set
    layout.colors.media-of-other-processes-follow
  (nil #.+blue+ nil) (#.+white+ #.+black+ nil) :nothing)

(define-regression layout.colors.media-of-other-processes-follow.own-foreground
    layout.colors.media-of-other-processes-follow
  (nil #.+blue+ nil) (#.+white+ #.+black+ nil) :foreground)

(define-regression layout.colors.media-of-other-processes-follow.own-background
    layout.colors.media-of-other-processes-follow
  (nil #.+blue+ nil) (#.+white+ #.+black+ nil) :background)

(define-regression layout.colors.media-of-other-processes-follow.inside-options
    layout.colors.media-of-other-processes-follow
  (nil #.+blue+ nil) (#.+white+ #.+black+ nil) :options)

(define-regression layout.colors.unsuitable-inks-change-nothing.setter
    layout.colors.unsuitable-inks-change-nothing
  (((push-button :label "abc") nil nil nil) ((push-button :label "abc") nil nil nil)
   ((push-button :label "abc") nil nil nil))
  (nil nil nil) :flipping :background :setter)

(define-regression layout.colors.unsuitable-inks-change-nothing.reinitialize
    layout.colors.unsuitable-inks-change-nothing
  (((push-button :label "abc") nil nil nil) ((push-button :label "abc") nil nil nil)
   ((push-button :label "abc") nil nil nil))
  (nil nil nil) "red" :foreground :reinitialize)

(define-regression layout.setter.text-size-is-checked.no-lines
  layout.setter.text-size-is-checked :nlines nil)

(define-regression layout.setter.text-size-is-checked.negative-lines
  layout.setter.text-size-is-checked :nlines -1)

(define-regression layout.setter.text-size-is-checked.pair
  layout.setter.text-size-is-checked :ncolumns (3 :line))

(define-regression layout.setter.gadget-setting.usual-lines layout.setter.gadget-setting
  :lines 0 0 (3 1) :column ((push-button :label "abc")) nil)

(define-regression layout.gadget.deactivation-ends-a-press.button
  layout.gadget.deactivation-ends-a-press
  (push-button :label "abc" :activate-callback note-gadget-call) 0 t t nil)

(define-regression layout.gadget.deactivation-ends-a-press.thumb
  layout.gadget.deactivation-ends-a-press
  (scroll-bar :value 50 :min-value 0 :max-value 100 :thumb-size 20 :orientation :vertical
              :height 200 :value-changed-callback note-gadget-call
              :drag-callback note-gadget-call)
  3 nil nil t)

(define-regression layout.gadget.deactivation-ends-a-press.slider
  layout.gadget.deactivation-ends-a-press
  (slider :value 50 :min-value 0 :max-value 100 :orientation :horizontal
          :value-changed-callback note-gadget-call :drag-callback note-gadget-call)
  3 t nil nil)

(define-regression layout.gadget.deactivation-ends-a-press.box-adjuster
  layout.gadget.deactivation-ends-a-press (clim-extensions:box-adjuster-gadget) 0 nil t t)

(define-regression layout.gadget.failing-client-leaves-no-old-look.button
  layout.gadget.failing-client-leaves-no-old-look (push-button :label "abc") nil)

(define-regression layout.gadget.failing-client-leaves-no-old-look.radio-box
  layout.gadget.failing-client-leaves-no-old-look (radio-box :choices ("a" "bcd")) t)

(define-regression layout.gadget.new-items.empty-vector
    layout.gadget.new-items-keep-only-available-values
  :option-pane :exclusive vector "" nil)

(define-regression layout.gadget.new-items.drop-option
    layout.gadget.new-items-keep-only-available-values
  :option-pane :exclusive vector "a" t)

(define-regression layout.gadget.new-items.keep-option
    layout.gadget.new-items-keep-only-available-values
  :option-pane :exclusive string "db" nil)

(define-regression layout.gadget.new-items.keep-one-of-two
    layout.gadget.new-items-keep-only-available-values
  :list-pane :nonexclusive list "cd" t)

(define-regression layout.gadget.wheel-moves-an-option-by-whole-steps.ten-small-parts
    layout.gadget.wheel-moves-an-option-by-whole-steps
  3 1 ((1 :single) (1 :single) (1 :single) (1 :single) (1 :single) (1 :single) (1 :single) (1 :single) (1 :single) (1 :single)))

(define-regression layout.gadget.wheel-moves-an-option-by-whole-steps.direction-turns
    layout.gadget.wheel-moves-an-option-by-whole-steps
  3 1 ((9 :double) (-1 :double) (2 :double) (10 :single)))

(define-regression layout.gadget.wheel-moves-a-slider-by-whole-steps.integer-stays-integer
    layout.gadget.wheel-moves-a-slider-by-whole-steps
  10 5 nil ((-10 :single)))

(define-regression layout.gadget.wheel-moves-a-slider-by-whole-steps.quanta
    layout.gadget.wheel-moves-a-slider-by-whole-steps
  10 5 t ((-10 :single)))

(define-regression layout.gadget.wheel-moves-a-slider-in-small-ranges.one-tenth
    layout.gadget.wheel-moves-a-slider-in-small-ranges
  0 1 5 :single ((-10 :single)))

(define-regression layout.gadget.wheel-moves-a-slider-in-small-ranges.down-to-the-end
    layout.gadget.wheel-moves-a-slider-in-small-ranges
  -1 2.0 10 :single
  ((10 :single) (10 :single) (10 :single) (10 :single) (10 :single)
   (10 :single) (10 :single) (10 :single) (10 :single) (10 :single)))

(define-regression layout.gadget.wheel-turns-pages-by-whole-steps.sideways-and-small
    layout.gadget.wheel-turns-pages-by-whole-steps
  ((0 :rational) (4 :single) (4 :single) (4 :single)))

(define-regression layout.gadget.missing-label-is-empty.push-button
  layout.gadget.missing-label-is-empty push-button ())

(define-regression layout.gadget.missing-label-is-empty.labelling
  layout.gadget.missing-label-is-empty climi::label-pane ())

(define-regression layout.gadget.missing-label-is-empty.title
  layout.gadget.missing-label-is-empty title-pane ())

(define-regression layout.gadget.slider-stays-in-its-space.no-labels
  layout.gadget.slider-stays-in-its-space :vertical nil nil nil nil 3 t)

(define-regression layout.gadget.slider-stays-in-its-space.value
  layout.gadget.slider-stays-in-its-space :vertical nil "abcd" nil t 100 nil)

(define-regression layout.gadget.slider-stays-in-its-space.horizontal
  layout.gadget.slider-stays-in-its-space :horizontal "a" nil 5 t 0 t)

(define-regression layout.gadget.slider-stays-in-its-space.horizontal-value
  layout.gadget.slider-stays-in-its-space :horizontal nil nil nil t 50 nil)

(define-regression layout.gadget.slider-stays-in-its-space.all-of-it
  layout.gadget.slider-stays-in-its-space :vertical "abcd" "a" 5 t 100 nil)

(define-regression layout.colors.setters-show-at-once.arrow-in-a-rounded-width
    layout.colors.setters-show-at-once
  (((push-button :label "abc") nil nil nil)
   ((slider :value 3 :min-value 0 :max-value 9 :show-value-p t :label "abc") nil nil (:fix :roman 5))
   ((option-pane :items ("ab" "cdefg" "h") :value "h") nil nil nil))
  (nil nil nil) (nil nil (:fix :roman 14)) t nil)

(define-regression layout.setter.text-style.list-beside-a-rounded-width
    layout.setter.text-style
  :row (toggle-button :label "abc" :value t)
  ((toggle-button :label "abc" :value t)
   (slider :value 3 :min-value 0 :max-value 9 :show-value-p t :label "abc")
   (list-pane :items ("ab" "cdefg" "h") :value "h"))
  ((:fix :roman 5) (:fix :roman 9)) 14 nil)

(define-regression layout.setter.gadget-setting.box-below-its-buttons
    layout.setter.gadget-setting
  :orientation 2 1 (0 0) :row nil nil)

(define-regression layout.colors.setters-show-at-once.cursor-of-a-field
    layout.colors.setters-show-at-once
  (((push-button :label "abc") nil nil nil)
   ((text-field :value "abc") nil nil (:fix :roman 5))
   ((push-button :label "abc") nil nil (:fix :roman 5)))
  (nil nil nil) (nil nil nil) nil nil)

(define-regression layout.colors.unsuitable-inks-change-nothing.cursor-of-a-field
    layout.colors.unsuitable-inks-change-nothing
  (((text-field :value "abc") nil nil (:fix :roman 5))
   ((push-button :label "abc") nil nil nil)
   ((push-button :label "abc") nil nil (:fix :roman 5)))
  (nil nil nil) :flipping :foreground :setter)

(define-regression layout.gadget.new-items-keep-only-available-values.pin-of-the-old-value
  layout.gadget.new-items-keep-only-available-values :list-pane :nonexclusive list "b" nil)

(define-regression layout.gadget.box-value-is-its-selection.radio-box
  layout.gadget.box-value-is-its-selection :radio-box 3 (0 2) nil)

(define-regression layout.gadget.box-value-is-its-selection.check-box
  layout.gadget.box-value-is-its-selection :check-box 3 (0 2) nil)

(define-regression layout.gadget.box-and-buttons-agree.order
  layout.gadget.box-and-buttons-agree :radio-box 2 0 nil)

(define-regression layout.gadget.box-and-buttons-agree.one-callback
  layout.gadget.box-and-buttons-agree :check-box 3 0 ((:select (0 1 2) t)))

(define-regression layout.gadget.box-and-buttons-agree.same-button-again
  layout.gadget.box-and-buttons-agree :radio-box 1 0 ((:press 0)))

(define-regression layout.gadget.box-and-buttons-agree.presses
  layout.gadget.box-and-buttons-agree :check-box 2 0 ((:press 1) (:press 0)))

(define-regression layout.gadget.scroll-bar-fractions.small-range
  layout.gadget.scroll-bar-fractions 0 1/2 ((:size 3) (:value 9)))

(define-regression layout.setter.gadget-setting.minimum layout.setter.gadget-setting
  :min-value 0 0 (0 1) :row nil nil)

(define-regression layout.setter.gadget-setting.maximum-with-its-value
  layout.setter.gadget-setting :max-value 1 0 (1 2) :row nil nil)

(define-regression layout.setter.same-gadget-setting.minimum layout.setter.same-gadget-setting
  :min-value 2 0)

(define-regression layout.gadget.value-stays-in-its-range.new-maximum
  layout.gadget.value-stays-in-its-range :slider ((:value 20) (:max 5)))

;;; The ledger of the examples in a window of 600 by 400, and the same without scroll bars.
(define-regression layout.stream-pane.size-alone-is-the-least-size.pin-1
  layout.stream-pane.size-alone-is-the-least-size 380 170 :both 61)

(define-regression layout.stream-pane.size-alone-is-the-least-size.pin-2
  layout.stream-pane.size-alone-is-the-least-size 380 170 nil 150)

(define-regression layout.setter.scroller-contents.larger layout.setter.scroller-contents
  :row t (push-button :label "abc")
  ((push-button :label "abc") (push-button :label "abc" :width 250 :height 300)) nil nil)

(define-regression layout.setter.scroller-contents.smaller layout.setter.scroller-contents
  :column :vertical (push-button :label "abc" :width 250 :height 300)
  ((push-button :label "abc") (list-pane :items ("ab" "cdefg" "h") :value "h")) t t)

(define-regression layout.setter.scroller-contents.next-page layout.setter.scroller-contents
  :row t (push-button :label "abc" :width 250 :height 300)
  ((push-button :label "abc") (push-button :label "abc" :width 250 :height 300)) nil nil)

(define-regression layout.setter.window-label.longer layout.setter.window-label
  "a" "abcabcabcabcabcabc" t t)

(define-regression layout.setter.window-label.same layout.setter.window-label
  "abc" "abc" nil nil)

(define-regression layout.setter.scroll-bars.taken-away layout.setter.scroll-bars
  :row t :vertical nil (push-button :label "abc" :width 250 :height 300))

(define-regression layout.setter.scroll-bars.exchanged layout.setter.scroll-bars
  :column t t t (push-button :label "abc" :width 250 :height 300))

(define-regression layout.setter.scroll-bars.added layout.setter.scroll-bars
  :row nil t nil (push-button :label "abc" :width 250 :height 300))

(define-regression layout.setter.viewport-region.inside layout.setter.viewport-region 40 30 10)

(define-regression layout.state.setter-does-it.in-another-process layout.state.setter-does-it
  ((:enabled t) (:shrunk t) (:enabled t) (:shrunk nil) (:disabled t) (:enabled nil)))

(define-regression layout.scroller.wheel-goes-by-whole-pixels.one-step
  layout.scroller.wheel-goes-by-whole-pixels 0 0 73/48 ((:wheel 10 :rational)))

(define-regression layout.scroller.wheel-goes-by-whole-pixels.first-step-from-a-part
  layout.scroller.wheel-goes-by-whole-pixels 0 0 4 ((:program 1201) (:wheel 1 :double)))

(define-regression layout.scroller.wheel-goes-by-whole-pixels.end-of-the-pane
  layout.scroller.wheel-goes-by-whole-pixels 0 3 4 ((:program 4000) (:wheel 10 :single)))

(define-regression layout.scroller.wheel-goes-by-whole-pixels.contents-begin-at-a-part
  layout.scroller.wheel-goes-by-whole-pixels 3 0 4 ((:wheel 1 :rational) (:wheel -25 :rational)))

(define-regression layout.scroller.wheel-goes-by-whole-pixels.beyond-the-first-place
  layout.scroller.wheel-goes-by-whole-pixels 1 0 4 ((:bar -1) (:bar 1) (:wheel 0 :rational)))

(define-regression layout.scroller.wheel-goes-by-whole-pixels.before-the-contents
  layout.scroller.wheel-goes-by-whole-pixels -1 0 4 ((:wheel 1 :rational)))

(define-regression layout.scroller.wheel-goes-by-whole-pixels.program-scrolls
  layout.scroller.wheel-goes-by-whole-pixels 0 0 73/48
  ((:program 400) (:wheel 3 :rational) (:program 1200) (:wheel 3 :rational)
   (:wheel 3 :rational) (:wheel 3 :rational)))

(define-regression layout.scroller.wheel-goes-by-whole-pixels.direction-turns
  layout.scroller.wheel-goes-by-whole-pixels 0 0 73/48
  ((:program 1200) (:wheel 3 :rational) (:wheel -3 :rational) (:wheel -3 :rational)))

(define-regression layout.scroller.small-steps-of-the-wheel-go-as-far-as-a-large-one.down
  layout.scroller.small-steps-of-the-wheel-go-as-far-as-a-large-one
  1/3 400 (1 1 1 1 1 1 1 1 1 1) nil :double nil)

(define-regression layout.scroller.small-steps-of-the-wheel-go-as-far-as-a-large-one.left
  layout.scroller.small-steps-of-the-wheel-go-as-far-as-a-large-one
  1/3 400 (1 1 1 1 1 1 1 1 1 1) t :single t)

(define-regression layout.scroller.a-step-back-of-a-bar-undoes-a-step.contents-begin-at-a-part
  layout.scroller.a-step-back-of-a-bar-undoes-a-step :both nil (0 -1) (0 1) 0 nil 1)

(define-regression layout.scroller.a-step-back-of-a-bar-undoes-a-step.sideways
  layout.scroller.a-step-back-of-a-bar-undoes-a-step :both t (-1 0) (1 0) 0 nil 1)

(define-regression layout.scroller.a-step-back-of-a-bar-undoes-a-step.height-of-a-line
  layout.scroller.a-step-back-of-a-bar-undoes-a-step :both nil (0 0) (0 20) 1/2 nil 1)

(define-regression layout.scroller.a-step-back-of-a-bar-undoes-a-step.pages
  layout.scroller.a-step-back-of-a-bar-undoes-a-step :both nil (0 -1) (0 1) 0 t 2)

(define-regression layout.scroller.a-step-back-of-a-bar-undoes-a-step.no-other-bar
  layout.scroller.a-step-back-of-a-bar-undoes-a-step :vertical nil (0 0) (400 400) 0 nil 1)

(define-regression layout.dialog.buttons-of-choices.drawn layout.dialog.buttons-of-choices
  (completion climi::radio-box-view) ("a" "bcd") t nil nil nil)

(define-regression layout.dialog.buttons-of-choices.options layout.dialog.buttons-of-choices
  (subset-completion climi::check-box-view) ("a" "bcd") nil #.+red+ #.+blue+ (:fix :bold 20))

(define-regression layout.gadget.room-for-an-indicator.low-picture
    layout.gadget.room-for-an-indicator
  :pattern 40 1)

(define-regression layout.colors.inactive-pictures-are-faded.record
    layout.colors.inactive-pictures-are-faded
  toggle-button :record 40 20 nil)

(define-regression layout.colors.inactive-pictures-are-faded.pattern
    layout.colors.inactive-pictures-are-faded
  push-button :pattern 40 20 nil)

(define-regression layout.dialog.panes-of-choices.option-pane-with-a-printer
    layout.dialog.panes-of-choices
  (completion climi::option-pane-view) ("a" "bcd") t)

(define-regression layout.dialog.panes-of-choices.list-pane-with-a-printer
    layout.dialog.panes-of-choices
  (subset-completion climi::list-pane-view) ("a") t)

(define-regression layout.dialog.panes-of-choices.option-pane-of-numbers
    layout.dialog.panes-of-choices
  (completion climi::option-pane-view) (1 22 333) nil)

(define-regression layout.dialog.choices-in-rows-and-columns.two-columns
    layout.dialog.choices-in-rows-and-columns
  (completion climi::radio-box-view) 5 nil 2 7)

(define-regression layout.dialog.choices-in-rows-and-columns.two-rows
    layout.dialog.choices-in-rows-and-columns
  (subset-completion climi::check-box-view) 5 2 nil 0)

(define-regression layout.gadget.box-starts-with-the-named-buttons.radio-box
  layout.gadget.box-starts-with-the-named-buttons :radio-box 3 (1))

(define-regression layout.gadget.box-starts-with-the-named-buttons.check-box
  layout.gadget.box-starts-with-the-named-buttons :check-box 3 (0 2))

(define-regression layout.gadget.box-refuses-an-unknown-name.radio-box
  layout.gadget.box-refuses-an-unknown-name :radio-box 2)

(define-regression layout.run.window-opens-after-the-before-methods.pin-1
    layout.run.window-opens-after-the-before-methods
  layout-own-top-level-frame :disabled given :nothing)

(define-regression layout.run.window-opens-after-the-before-methods.pin-2
    layout.run.window-opens-after-the-before-methods
  layout-prepared-frame :disowned computed :enable)

(define-regression layout.make.panes-are-found-while-the-frame-is-initialized.pin-1
    layout.make.panes-are-found-while-the-frame-is-initialized
  (:get-frame-pane) :around nil nil t)

(define-regression layout.make.panes-are-found-while-the-frame-is-initialized.pin-2
    layout.make.panes-are-found-while-the-frame-is-initialized
  (:frame-panes) :after t t nil)

(define-regression layout.make.panes-are-found-while-the-frame-is-initialized.pin-3
    layout.make.panes-are-found-while-the-frame-is-initialized
  () :after t nil nil)
