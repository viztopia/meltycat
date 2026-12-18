# Changes from the original silent v2 reference

`score.js`, `hybrid.js` and `art.js` are the original prototype's files. MeltyCat 0.7.5 changes them as below. `golden.json` is generated from
the files as they are here.

1. `hybrid.js`: the finished box rests where the three-cell box arrives (`sixHome = HOME`, was -21), clear of the cat's face.

Rules the apps add on top of the reference, not modelled in these files:

2. Room: a visit uses the largest box that fits, N from 3 to 6. Filling the N-cell box ends the visit with N paper cats, the
   N-cell box resting at `HOME`. A box of n cells needs `max(60 + 27(n-3) - home(n), 43 + 17/8 + 27(n-3) + 53) + 2` cat units
   left of the cat, where `home(n) = -53 + 14.9(n-3)`.
3. Leaving: a box nobody holds for 6 s, or one held still for 20 s, packs up and goes over 0.6 s. It slides to x = -218,
   closes its lid and fades (alpha `1 - s(age, 0.15, 0.55)`). Events `leave` and `end-leave`.
4. Fades: the auto and finished boxes fade as they slide away, alpha `1 - s(t, exit + 0.1, exit + 0.7)` of their plan's
   exit. A visit sent home early fades with the cat's 0.35 s ease back.
5. Drawing: the end of the box by the cat is open. Draw only the far (left) end wall and its lid wing, not the near ones.
