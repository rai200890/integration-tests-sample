defmodule IntegrationTests.DataCase do
  @moduledoc """
  ExUnit case for tests that use `IntegrationTests.Repo` inside the SQL Sandbox.
  """

  use ExUnit.CaseTemplate

  using do
    quote do
      alias IntegrationTests.Repo

      import Ecto
      import Ecto.Changeset
      import Ecto.Query
      import IntegrationTests.DataCase
    end
  end

  setup tags do
    pid = Ecto.Adapters.SQL.Sandbox.start_owner!(IntegrationTests.Repo, shared: not tags[:async])
    on_exit(fn -> Ecto.Adapters.SQL.Sandbox.stop_owner(pid) end)
    :ok
  end

  @doc """
  Transforms changeset errors into a map of messages.
  """
  @spec errors_on(Ecto.Changeset.t()) :: %{atom() => [String.t()]}
  def errors_on(changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {message, opts} ->
      Enum.reduce(opts, message, fn {key, value}, acc ->
        String.replace(acc, "%{#{key}}", to_string(value))
      end)
    end)
  end
end
