# Release criteria

- Compile the actual Swift files on Apple’s toolchain. Verify paired transfers, income status, changing an account’s group, duplicate imports, rejected invalid backups, decimal parsing and recurrence using in-memory storage.
- Build the iPhone arm64 executable. Verify the bundle ID, deployment version, payload layout and device architecture before publishing.
- Exercise launch and the three root screens with disposable data on a simulator. Record the actual runtime and device, and distinguish this from physical device testing.
- Audit legibility, interactive controls, amount privacy, VoiceOver labels and reduced motion. Check iPhone 13 on iOS 27.0.1 in LiveContainer separately.
