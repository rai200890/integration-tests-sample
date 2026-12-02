defmodule IntegrationTests.IntegrationCase do
  @moduledoc """
  ExUnit case for tests that wipe the database with `DatabaseCleaner` (truncate).

  Prefer this over Sandbox when code under test uses connections outside the
  test process (HTTP apps, workers) or when you need a hard table wipe.
  """

  use ExUnit.CaseTemplate

  alias IntegrationTests.DatabaseCleaner

  using do
    quote do
      alias IntegrationTests.Repo

      import Ecto
      import Ecto.Changeset
      import Ecto.Query
    end
  end

  setup do
    Ecto.Adapters.SQL.Sandbox.checkout(IntegrationTests.Repo, sandbox: false)
    DatabaseCleaner.clean_database(IntegrationTests.Repo, :truncate)
    :ok
  end
end
