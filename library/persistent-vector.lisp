; Persistent vectors, as in Clojure: a trie of nodes of 32 slots, and a tail of up to 32 elements
; that stays out of it. Nothing here changes a vector, a node or a tail once it is made: an
; operation copies the path that it touches and shares the rest, so every version of a vector stays
; as it was.
;
; A vector is a vector of four: the number of its elements, the shift of its root, the root and the
; tail. The shift is the number of bits of an index that the levels above the leaves take: 5 for a
; root whose children are leaves, 10 for one whose children are those, and so on. A node is a vector
; of 32 slots, `nil` where nothing is yet. A leaf is a node of elements. The tail has as many slots
; as it holds elements, from 0 to 32, and is a leaf when it is pushed into the trie.
;
; It is Lisp-0, with nothing but the primitives and the prelude under it. A function that recurses
; in other than tail position goes no deeper than the trie: 4 nodes for a vector of a million.
;
; A prototype, which nothing loads. A vector here is an ordinary `vector`, which `vector-set!` can
; still break: it has no type of its own and no equality or hash by contents, and `nth` and `conj`
; do not tell it from a list. Nothing is freed, and an `assoc` allocates a node of 264 bytes for
; each level of the trie, so a program that updates in a loop waits for the collector.

; Lisp-0 has no error of a program's own: this stops with the error of an index out of range.
(def pv-fail (fn () (vector-get (vector 0) 0)))

(def pv-make
  (fn (count shift root tail)
    (let ((new (vector 4)))
      (vector-set! new 0 count)
      (vector-set! new 1 shift)
      (vector-set! new 2 root)
      (vector-set! new 3 tail)
      new)))
(def pv-count (fn (v) (vector-get v 0)))
(def pv-shift (fn (v) (vector-get v 1)))
(def pv-root (fn (v) (vector-get v 2)))
(def pv-tail (fn (v) (vector-get v 3)))

(def pv-empty-root (vector 32))
(def pv-empty (pv-make 0 5 pv-empty-root (vector 0)))

; Writes the slots of `node` from `i` up to `count` into `new`.
(def pv-copy-from!
  (fn (node new i count)
    (cond ((< i count)
           (vector-set! new i (vector-get node i))
           (pv-copy-from! node new (+ i 1) count)))))
; A vector of `size` slots with the first `count` of the node, which has at least that many.
(def pv-copy
  (fn (node size count)
    (let ((new (vector size)))
      (pv-copy-from! node new 0 count)
      new)))
(def pv-clone (fn (node) (pv-copy node (vector-length node) (vector-length node))))

; A tail of one element.
(def pv-single
  (fn (value)
    (let ((new (vector 1)))
      (vector-set! new 0 value)
      new)))

; The index of the first element of the tail.
(def pv-tail-offset
  (fn (v)
    (if (< (pv-count v) 33)
        0
        (shift-left (shift-right (- (pv-count v) 1) 5) 5))))

; The slot of a node at `level` that the index goes down: the 5 bits of it that start at `level`.
(def pv-slot (fn (i level) (bit-and (shift-right i level) 31)))

(def pv-descend
  (fn (node level i)
    (if (< 0 level)
        (pv-descend (vector-get node (pv-slot i level)) (- level 5) i)
        node)))

; The leaf or the tail that holds the element at the index, which is in range.
(def pv-array-for
  (fn (v i)
    (if (< i (pv-tail-offset v))
        (pv-descend (pv-root v) (pv-shift v) i)
        (pv-tail v))))

(def pv-in-range? (fn (v i) (and (<= 0 i) (< i (pv-count v)))))

; The element at the index.
(def pv-nth
  (fn (v i)
    (if (pv-in-range? v i)
        (vector-get (pv-array-for v i) (bit-and i 31))
        (pv-fail))))

; A copy of the node with `value` at the index, which is in the part of the trie below it.
(def pv-assoc-in
  (fn (node level i value)
    (let ((copy (pv-clone node)))
      (if (< 0 level)
          (vector-set! copy
                       (pv-slot i level)
                       (pv-assoc-in (vector-get node (pv-slot i level)) (- level 5) i value))
          (vector-set! copy (bit-and i 31) value))
      copy)))

; The vector with `value` at the index, which is in range or is the count: then it is added.
(def pv-assoc
  (fn (v i value)
    (cond ((identical? i (pv-count v)) (pv-conj v value))
          ((not (pv-in-range? v i)) (pv-fail))
          ((< i (pv-tail-offset v))
           (pv-make (pv-count v)
                    (pv-shift v)
                    (pv-assoc-in (pv-root v) (pv-shift v) i value)
                    (pv-tail v)))
          (t (let ((tail (pv-clone (pv-tail v))))
               (vector-set! tail (bit-and i 31) value)
               (pv-make (pv-count v) (pv-shift v) (pv-root v) tail))))))

; A chain of nodes of one child each, `level` bits deep, with the leaf at the end of it.
(def pv-new-path
  (fn (level leaf)
    (if (identical? level 0)
        leaf
        (let ((new (vector 32)))
          (vector-set! new 0 (pv-new-path (- level 5) leaf))
          new))))

; A copy of the node `parent` with the leaf pushed in at the end of the trie. `count` is that of the
; vector before the push, so that the slot is the one of its last element.
(def pv-push-tail
  (fn (count level parent leaf)
    (let ((copy (pv-clone parent))
          (slot (pv-slot (- count 1) level)))
      (vector-set! copy
                   slot
                   (cond ((identical? level 5) leaf)
                         ((vector-get parent slot)
                          (pv-push-tail count (- level 5) (vector-get parent slot) leaf))
                         (t (pv-new-path (- level 5) leaf))))
      copy)))

; The vector with a full tail, pushed into the trie, and a tail of the new element. A root that is
; full gets a new one above it.
(def pv-conj-full
  (fn (v value)
    (let ((count (pv-count v))
          (shift (pv-shift v)))
      (if (< (shift-left 1 shift) (shift-right count 5))
          (let ((root (vector 32)))
            (vector-set! root 0 (pv-root v))
            (vector-set! root 1 (pv-new-path shift (pv-tail v)))
            (pv-make (+ count 1) (+ shift 5) root (pv-single value)))
          (pv-make (+ count 1)
                   shift
                   (pv-push-tail count shift (pv-root v) (pv-tail v))
                   (pv-single value))))))

; The vector with `value` added at the end.
(def pv-conj
  (fn (v value)
    (if (< (vector-length (pv-tail v)) 32)
        (let ((size (vector-length (pv-tail v))))
          (let ((tail (pv-copy (pv-tail v) (+ size 1) size)))
            (vector-set! tail size value)
            (pv-make (+ (pv-count v) 1) (pv-shift v) (pv-root v) tail)))
        (pv-conj-full v value))))

; A copy of the node without the last leaf of the trie, or `nil` if that leaves it empty. `count` is
; that of the vector before the pop, whose tail is the one element after the trie.
(def pv-pop-tail
  (fn (count level node)
    (let ((slot (pv-slot (- count 2) level)))
      (cond ((< 5 level)
             (let ((child (pv-pop-tail count (- level 5) (vector-get node slot))))
               (if (or child (< 0 slot))
                   (let ((copy (pv-clone node)))
                     (vector-set! copy slot child)
                     copy))))
            ((< 0 slot)
             (let ((copy (pv-clone node)))
               (vector-set! copy slot nil)
               copy))))))

; The vector whose tail is of one element, without it: the last leaf of the trie is the new tail. A
; root left with one child is replaced by it.
(def pv-pop-last
  (fn (v)
    (let ((count (pv-count v))
          (shift (pv-shift v))
          (leaf (pv-array-for v (- (pv-count v) 2)))
          (root (pv-pop-tail (pv-count v) (pv-shift v) (pv-root v))))
      (cond ((not root) (pv-make (- count 1) shift pv-empty-root leaf))
            ((and (< 5 shift) (not (vector-get root 1)))
             (pv-make (- count 1) (- shift 5) (vector-get root 0) leaf))
            (t (pv-make (- count 1) shift root leaf))))))

; The vector without its last element.
(def pv-pop
  (fn (v)
    (cond ((identical? (pv-count v) 0) (pv-fail))
          ((identical? (pv-count v) 1) pv-empty)
          ((< 1 (vector-length (pv-tail v)))
           (let ((size (- (vector-length (pv-tail v)) 1)))
             (pv-make (- (pv-count v) 1)
                      (pv-shift v)
                      (pv-root v)
                      (pv-copy (pv-tail v) size size))))
          (t (pv-pop-last v)))))

; Lists and vectors.

(def pv-from-list-onto
  (fn (v list)
    (if list (pv-from-list-onto (pv-conj v (first list)) (rest list)) v)))
(def pv-from-list (fn (list) (pv-from-list-onto pv-empty list)))

(def pv-to-list-from
  (fn (v i elements)
    (if (< i 0)
        elements
        (pv-to-list-from v (- i 1) (pair (pv-nth v i) elements)))))
(def pv-to-list (fn (v) (pv-to-list-from v (- (pv-count v) 1) nil)))
