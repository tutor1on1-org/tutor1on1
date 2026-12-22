final _preferences = <String, String>{};

String? readViewPreferences(String key) => _preferences[key];

void writeViewPreferences(String key, String value) =>
    _preferences[key] = value;
