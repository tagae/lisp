; Checks library/persistent-vector.lisp against lists. It is loaded after the prelude, the helpers
; of the checks (check/support.lisp) and that file. A check that fails writes its label and the
; step that it failed at, and the program ends with `done`.

(def expect
  (fn (label step holds)
    (cond ((not holds)
           (print label)
           (print " at ")
           (print (integer->string step))
           (print "\n")))))

; The model: a list, with each operation done the slow way.

(def model-nth
  (fn (list i) (if (identical? i 0) (first list) (model-nth (rest list) (- i 1)))))
(def model-assoc-onto
  (fn (list i value done)
    (if (identical? i 0)
        (reverse-onto done (pair value (rest list)))
        (model-assoc-onto (rest list) (- i 1) value (pair (first list) done)))))
(def model-assoc (fn (list i value) (model-assoc-onto list i value nil)))
(def model-conj (fn (elements value) (append elements (list value))))
(def model-pop (fn (list) (reverse (rest (reverse list)))))

(def same-list?
  (fn (a b)
    (if (and a b)
        (and (identical? (first a) (first b)) (same-list? (rest a) (rest b)))
        (identical? a b))))

; Park and Miller's generator, which stays within a fixnum.
(def next-random (fn (x) (remainder (* x 48271) 2147483647)))

; Everything: the count and all the elements.
(def check-same
  (fn (label step v model)
    (expect label step (identical? (pv-count v) (length model)))
    (expect label step (same-list? (pv-to-list v) model))))

; The count, and the elements at the ends.
(def check-ends
  (fn (label step v model)
    (expect label step (identical? (pv-count v) (length model)))
    (cond ((< 0 (pv-count v))
           (expect label step (identical? (pv-nth v 0) (first model)))
           (expect label
                   step
                   (identical? (pv-nth v (- (pv-count v) 1))
                               (model-nth model (- (pv-count v) 1))))))))

; The sizes where the tail fills, and where the trie gets a level.
(def edge-sizes '(31 32 33 64 65 1023 1024 1025 1055 1056 1057 1088 1089 1090))

; The versions that the walks passed through, each with its model, in a vector of one element. They
; must not change as the walks go on.
(def snapshots (vector 1))

(def remember!
  (fn (v model)
    (vector-set! snapshots 0 (pair (pair v model) (vector-get snapshots 0)))))

(def check-snapshots
  (fn (versions)
    (cond (versions
           (check-same "snapshot"
                       (length (rest (first versions)))
                       (first (first versions))
                       (rest (first versions)))
           (check-snapshots (rest versions))))))

; Does `steps` random operations on the vector and the list that models it, and checks them against
; each other after each: a conj below `conj-limit` out of 100, an assoc below `assoc-limit` and a
; pop above it. An assoc may be at the end, where it is a conj. Gives the vector and the list that
; the walk ends with.
(def walk
  (fn (v model seed step steps conj-limit assoc-limit)
    (if (< step steps)
        (let ((roll (remainder seed 100))
              (seed2 (next-random seed))
              (value (+ (* step 7) 1)))
          (cond ((or (< roll conj-limit) (identical? (pv-count v) 0))
                 (walk-on (pv-conj v value) (model-conj model value) seed2 step steps conj-limit
                          assoc-limit))
                ((< roll assoc-limit)
                 (let ((i (remainder seed2 (+ (pv-count v) 1))))
                   (walk-on (pv-assoc v i value) (model-assoc model i value) (next-random seed2)
                            step steps conj-limit assoc-limit)))
                (t (walk-on (pv-pop v) (model-pop model) seed2 step steps conj-limit
                            assoc-limit))))
        (pair v model))))

(def walk-on
  (fn (v model seed step steps conj-limit assoc-limit)
    (check-ends "ends" step v model)
    (if (or (identical? (remainder step 40) 0) (member? (pv-count v) edge-sizes))
        (check-same "same" step v model))
    (if (identical? (remainder step 100) 0) (remember! v model))
    (walk v model seed (+ step 1) steps conj-limit assoc-limit)))

; Pops all of it, checking the count as it goes.
(def pop-all
  (fn (v model)
    (cond ((< 0 (pv-count v))
           (expect "pop-all" (pv-count v) (identical? (pv-count v) (length model)))
           (pop-all (pv-pop v) (model-pop model)))
          (t (expect "pop-all empty" 0 (identical? (pv-count v) 0))))))

; Up past the size where the trie gets a level, back down below it, around, and down to nothing.
(def run-walks
  (fn ()
    (let ((up (walk pv-empty nil 1 0 1250 94 97)))
      (let ((down (walk (first up) (rest up) 7 0 500 10 20)))
        (let ((around (walk (first down) (rest down) 13 0 600 45 55)))
          (pop-all (first around) (rest around)))))))

(run-walks)
(check-snapshots (vector-get snapshots 0))

; Large vectors, by the value i * 7 + 1 at the index i, for the transitions of the shift.

(def element-at (fn (i) (+ (* i 7) 1)))
(def build-to
  (fn (v n)
    (if (< (pv-count v) n) (build-to (pv-conj v (element-at (pv-count v))) n) v)))
(def check-elements
  (fn (label v i)
    (cond ((< i (pv-count v))
           (expect label i (identical? (pv-nth v i) (element-at i)))
           (check-elements label v (+ i 1))))))

(def v1056 (build-to pv-empty 1056))
(def v1057 (pv-conj v1056 (element-at 1056)))
(def v32800 (build-to v1057 32800))
(def v32801 (pv-conj v32800 (element-at 32800)))
(def v33100 (build-to v32801 33100))

(expect "shift at 1056" 1056 (identical? (pv-shift v1056) 5))
(expect "shift at 1057" 1057 (identical? (pv-shift v1057) 10))
(expect "shift at 32800" 32800 (identical? (pv-shift v32800) 10))
(expect "shift at 32801" 32801 (identical? (pv-shift v32801) 15))
(expect "shift at 33100" 33100 (identical? (pv-shift v33100) 15))

(check-elements "elements of 33100" v33100 0)
(check-elements "elements of 1056, after the others" v1056 0)
(check-elements "elements of 1057, after the others" v1057 0)
(check-elements "elements of 32800, after the others" v32800 0)

; Popping goes back down the same levels.
(expect "pop to 32800" 0 (identical? (pv-shift (pv-pop v32801)) 10))
(check-elements "elements of the pop to 32800" (pv-pop v32801) 0)
(expect "pop to 1056" 0 (identical? (pv-shift (pv-pop v1057)) 5))
(check-elements "elements of the pop to 1056" (pv-pop v1057) 0)
(expect "pop to 1056, count" 0 (identical? (pv-count (pv-pop v1057)) 1056))

; An assoc and a conj share what they do not touch, and leave the vector as it was.
(def assoced (pv-assoc v33100 5 'five))
(expect "assoc: the new one" 0 (identical? (pv-nth assoced 5) 'five))
(expect "assoc: the old one" 0 (identical? (pv-nth v33100 5) (element-at 5)))
(expect "assoc: root child shared"
        0
        (identical? (vector-get (pv-root v33100) 1) (vector-get (pv-root assoced) 1)))
(expect "assoc: root child copied"
        0
        (not (identical? (vector-get (pv-root v33100) 0) (vector-get (pv-root assoced) 0))))
(expect "assoc: tail shared" 0 (identical? (pv-tail v33100) (pv-tail assoced)))
(def assoced-tail (pv-assoc v33100 33099 'last))
(expect "assoc in the tail: root shared" 0 (identical? (pv-root v33100) (pv-root assoced-tail)))
(expect "assoc in the tail: the new one" 0 (identical? (pv-nth assoced-tail 33099) 'last))
(expect "assoc in the tail: the old one" 0
        (identical? (pv-nth v33100 33099) (element-at 33099)))
(expect "conj: root shared" 0 (identical? (pv-root v33100) (pv-root (pv-conj v33100 'next))))
(expect "empty is still empty" 0 (identical? (pv-count pv-empty) 0))

; `nil` is an element like any other.
(def build-nils (fn (v n) (if (< (pv-count v) n) (build-nils (pv-conj v nil) n) v)))
(def many-nils (pv-assoc (build-nils pv-empty 1100) 1050 'x))
(expect "nils: count" 0 (identical? (pv-count many-nils) 1100))
(expect "nils: the new one" 0 (identical? (pv-nth many-nils 1050) 'x))
(expect "nils: the others" 0 (identical? (pv-nth many-nils 1049) nil))
(expect "nils: the last" 0 (identical? (pv-nth (pv-pop many-nils) 1098) nil))

(print "done\n")
