; Checks the assembler (compiler/assembler.lisp), loaded after the prelude. The words that are
; expected are those that another assembler makes. A check that fails writes its name, and the
; program ends with `done`.

(def expect (fn (name holds) (if holds nil (print (string-append name "\n")))))

; The word of the instruction at `index` of an assembly.
(def word-at (fn (assembly index) (read-32 (assembly-code assembly) (* index 4))))
(def is-word
  (fn (name assembly index word) (expect name (identical? (word-at assembly index) word))))

; Numbers as bytes.
(def b (buffer))
(emit-64! b 0x123456789AB)
(expect "emit-64!"
        (and (identical? (buffer-length b) 8)
             (identical? (buffer-get b 0) 0xAB)
             (identical? (buffer-get b 5) 0x01)
             (identical? (buffer-get b 7) 0)))
(expect "read-32" (identical? (read-32 b 0) 0x456789AB))
(patch-32! b 4 0xFEDCBA98)
(expect "patch-32!" (identical? (read-32 b 4) 0xFEDCBA98))
(align! b 16)
(expect "align!" (identical? (buffer-length b) 16))
(align! b 16)
(expect "align!-aligned" (identical? (buffer-length b) 16))
(expect "align-up" (and (identical? (align-up 0 8) 0) (identical? (align-up 9 8) 16)))

; Instructions without labels.
(def a (assembly))
(movz! a 0 1 0)
(movz! a 16 4 0)
(movz! a 3 0xFFFF 3)
(movk! a 5 0x1234 1)
(add-immediate! a 1 2 4095)
(subtract-immediate! a 19 19 1)
(store-byte! a 3 1 0)
(store-byte! a 30 29 4095)
(supervisor-call! a 0x80)
(is-word "movz" a 0 0xD2800020)
(is-word "movz-x16" a 1 0xD2800090)
(is-word "movz-shifted" a 2 0xD2FFFFE3)
(is-word "movk" a 3 0xF2A24685)
(is-word "add" a 4 0x913FFC41)
(is-word "subs" a 5 0xF1000673)
(is-word "strb" a 6 0x39000023)
(is-word "strb-offset" a 7 0x393FFFBE)
(is-word "svc" a 8 0xD4001001)

; Branches forward and backward.
(def c (assembly))
(def back (label))
(def ahead (label))
(def far-ahead (label))
(place! c back)
(branch! c ahead)
(branch! c back)
(place! c ahead)
(branch-if! c condition-not-equal back)
(branch-if! c condition-equal far-ahead)
(place! c far-ahead)
(link! c 0x100004000 0x100008000)
(is-word "b-forward" c 0 0x14000002)
(is-word "b-backward" c 1 0x17FFFFFF)
(is-word "b.ne" c 2 0x54FFFFC1)
(is-word "b.eq" c 3 0x54000020)

; Addresses: `adrp` and `add`, with the page ahead, behind, and the same.
(def reach
  (fn (data-offset code-address data-address)
    (let ((new (assembly))
          (target (label)))
      (do (emit-zeros! (assembly-data new) data-offset)
          (place-data! new target)
          (address! new 1 target)
          (link! new code-address data-address)
          new))))
(def forward (reach 0x10 0x100000FF8 0x100004000))
(is-word "adrp-forward" forward 0 0x90000021)
(is-word "add-forward" forward 1 0x91004021)
(def backward (reach 0xFFC 0x100008000 0x100004000))
(is-word "adrp-backward" backward 0 0x90FFFFE1)
(is-word "add-backward" backward 1 0x913FF021)
(def next-page (reach 0 0x100000000 0x100001000))
(is-word "adrp-one-page" next-page 0 0xB0000001)
(def same-page (reach 8 0x100000000 0x100000000))
(is-word "adrp-same-page" same-page 0 0x90000001)
(is-word "add-same-page" same-page 1 0x91002021)

(print "done\n")
