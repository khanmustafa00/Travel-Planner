# Travel Planner

Travel Planner is a Flutter web app for budget-checked trip planning in
Gilgit-Baltistan.

## Run locally

Use the VS Code **Travel Planner (Web Server - port 5050)** launch
configuration, then open the printed URL in Chrome, or run:

```powershell
flutter run -d chrome --web-port 5050
```

Port `5000` is intentionally not used because it is occupied by PostgreSQL on
the development machine. The fixed port makes the demo URL predictable:
<http://localhost:5050>.

The first debug launch can take about a minute while Flutter compiles the
project and initializes Chrome. Later launches and hot reloads are faster
because the generated build is cached. For a presentation, start the app once
before demonstrating it and leave the Flutter process running.
