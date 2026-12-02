defmodule IntegrationTests.DatabaseCleaner do
  @moduledoc """
  Truncates public tables between tests (integration-style wipe).

  Runs `TRUNCATE ... RESTART IDENTITY CASCADE` in a transaction with
  `session_replication_role = replica` so FK checks/triggers are skipped.
  Retries on deadlock. Preserves tables listed in app env
  `:database_cleaner_preserved_tables`.
  """

  @truncate_attempts 8
  @truncate_retry_base_ms 100

  @doc """
  Clears all public base tables on `repo` except preserved ones.
  """
  @spec clean_database(module(), :truncate) :: :ok
  def clean_database(repo, strategy \\ :truncate)

  def clean_database(repo, :truncate) do
    case get_tables(repo) do
      [] -> :ok
      tables -> truncate_with_retry!(repo, tables, @truncate_attempts)
    end

    :ok
  end

  defp truncate_with_retry!(repo, tables, attempts_left) do
    truncate_tables!(repo, tables)
  rescue
    e in Postgrex.Error ->
      if retryable?(e) and attempts_left > 1 do
        Process.sleep(backoff_ms(attempts_left))
        truncate_with_retry!(repo, tables, attempts_left - 1)
      else
        reraise e, __STACKTRACE__
      end
  end

  defp truncate_tables!(repo, tables) do
    repo.transaction(
      fn ->
        repo.query!("SET LOCAL session_replication_role = replica", [], timeout: :infinity)

        repo.query!(
          "TRUNCATE TABLE #{Enum.join(tables, ",")} RESTART IDENTITY CASCADE",
          [],
          timeout: :infinity
        )
      end,
      timeout: :infinity
    )
  end

  defp retryable?(%Postgrex.Error{postgres: %{code: :deadlock_detected}}), do: true
  defp retryable?(%Postgrex.Error{postgres: %{code: :admin_shutdown}}), do: true
  defp retryable?(_), do: false

  defp backoff_ms(attempts_left) do
    attempt = @truncate_attempts - attempts_left
    @truncate_retry_base_ms * Integer.pow(2, attempt) + :rand.uniform(@truncate_retry_base_ms)
  end

  defp get_tables(repo) do
    preserved =
      :integration_tests
      |> Application.fetch_env!(:database_cleaner_preserved_tables)
      |> Enum.map_join(", ", &"'#{&1}'")

    repo.query!(
      """
      SELECT table_name
      FROM information_schema.tables
      WHERE table_schema = 'public'
        AND table_type = 'BASE TABLE'
        AND table_name NOT IN (#{preserved})
      ORDER BY table_name;
      """,
      [],
      timeout: :infinity
    ).rows
    |> List.flatten()
    |> Enum.map(&"public.#{&1}")
  end
end
