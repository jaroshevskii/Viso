# 1. Dates keep the precision people remember

Status: accepted, 26 December 2026

## Context

Someone looking at an old print says "summer 1984", "around 1985" or "before the move in 1990".
Storing these as `Date` means choosing a day nobody mentioned, and other programs then show
1 January 1984 as a fact. We saw ImageIO do exactly this when it was given only a year.

## Decision

`HistoricalDate` stores what was said: a day, month, season, year, decade, range or open end, and how
sure the author was. Impossible values can't be created. `CalendarDay` has no time or time zone, so
a day never shifts between devices.

Dates are written as text in EDTF, the Library of Congress format: "summer 1984" is `1984-22`.
EDTF writes "between 1983 and 1986" as `[1983..1986]`. The similar `1983/1986` is something that
lasted from 1983 to 1986, so we reject it instead of reading it as a range.
Only a single certain day may go into formats that require a full date, such as EXIF.

Two dates for the same photo are *same*, *compatible*, *doubtful* or *contradictory*. "Around 1985"
against "1987" is doubtful, not contradictory: the app should ask, not declare a conflict.

## Alternatives

- **`Date` with a precision flag.** Smaller, but every reader has to remember the flag, and time
  zones still apply.
- **A first and last day.** Easy to sort, but "summer 1984" and "June to August 1984" become the
  same thing, and doubt is lost.
- **An EDTF library.** A GitHub search found no standalone one in Swift, and we need a small part
  of the standard.

## Consequences

- Sorting needs a rule for wide and open dates. It belongs to the screens that sort.
- Both ends of a range need the same kind of precision, as EDTF requires. "Between summer 1984 and
  1986" has to be entered with matching ends, such as two years or two months.
- EDTF doesn't say whether decades, seasons or doubt may appear inside a range. We write them, but
  other readers, such as edtf.js, may refuse them. Exporters have to allow for that.
- Seasons use northern months; EDTF itself ties these season codes to no hemisphere. "Winter 1984"
  has two readings, the one that ended and the one that began that year, so December 1983 fits it
  and July 1984 doesn't.
- "Around" has no width, so "around 1985" against "1885" is doubtful, not contradictory.
- Not covered yet: a day without a year, "1983 or 1985", early or late in a decade, centuries.
- Years are limited to 1000 through 2999.
