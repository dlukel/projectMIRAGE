# Report

- `MIRAGE_report.pdf` the 5 pages plus the fold-out state diagram
- `MIRAGE_booklet.pdf` the printed booklet, same report with the FSM tables, screenshots and board photos after it
- `MIRAGE_slides.pdf` the demo slides
- `MIRAGE_programme.pdf` the one page sheet for the room

Build from `src/` with xelatex, run each one twice.

```
xelatex ieee.tex
xelatex -jobname=ieee_submission "\def\bookletmode{0}\input{ieee.tex}"
xelatex deck_mirage.tex
xelatex programme.tex
```
