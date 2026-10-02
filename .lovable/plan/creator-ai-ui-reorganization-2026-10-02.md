# Creator Ai UI reorganization

## Build
- Reorder and clearly label the bottom menu: Home, Images, Videos, Chat, Profile.
- Replace the Library tab with Profile while keeping generated work available from Home and the creation pages.
- Rebuild the Images and Videos pages as compact, chat-like creation workspaces that fit above the menu: results area, prompt box, essential options, and the Create button in one panel.
- Show each page’s latest generated items in its results area and place all recent creations above sample content on Home.
- Remove favorites from cards and screens, and replace initials with a polished default boy avatar.
- Complete Profile with creation counts, credits, practical preferences, account controls, support, privacy, terms, app version, and data-management actions.

## Technical details
- Keep the existing Flutter architecture and on-device persistence.
- Update tab indexes and cross-page navigation consistently.
- Use viewport-aware layouts so creation pages do not scroll or collide with the floating menu, including when the keyboard opens.
- Update widget tests for the new navigation and generation flow, then validate with Flutter analysis and tests where available.