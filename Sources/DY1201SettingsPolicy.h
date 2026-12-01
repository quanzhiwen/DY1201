#ifndef DY1201_SETTINGS_POLICY_H
#define DY1201_SETTINGS_POLICY_H

static inline int DY1201SettingsIsMainPage(int hasAccountSection, int isMainController, int isSearching) {
    return hasAccountSection || (isMainController && !isSearching);
}

#endif
