ExUnit.start(exclude: [:integration, :db, :toxiproxy])

Ecto.Adapters.SQL.Sandbox.mode(IntegrationTests.Repo, :manual)
