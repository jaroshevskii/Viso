# 1. Dates keep the precision people remember

Status: accepted, 26 December 2026

## Context

Someone looking at an old print says "summer 1984", "around 1985" or "before the move in 1990".
Storing these as `Date` means choosing a day nobody mentioned, and other programs then show
1 January 1984 as a fact. We saw ImageIO do exactly this when it was given only a year.

## Decision

`HistoricalDate` stores what was said: a day, month, season, year, decade, span or open end, and how
sure the author was. Impossible values can't be created. `CalendarDay` has no time or time zone, so
a day never shifts between devices.

Dates are written as text in EDTF, the Library of Congress format: "summer 1984" is `1984-22`.
Only a single certain day may go into formats that require a full date, such as EXIF.

Two dates for the same photo are *same*, *compatible*, *doubtful* or *contradictory*. "Around 1985"
against "1987" is doubtful, not contradictory: the app should ask, not declare a conflict.

## Alternatives

- **`Date` with a precision flag.** Smaller, but every reader has to remember the flag, and time
  zones still apply.
- **A first and last day.** Easy to sort, but "summer 1984" and "June to August 1984" become the
  same thing, and doubt is lost.
- **An EDTF library.** A GitHub search found none in Swift, and we need a small part of the standard.

## Consequences

- Sorting needs a rule for wide and open dates. It belongs to the screens that sort.
- Seasons use northern months. "Winter 1984" covers January 1984 through February 1985, because it
  can mean the winter that began or the one that ended that year.
- Years are limited to 1000 through 2999.
