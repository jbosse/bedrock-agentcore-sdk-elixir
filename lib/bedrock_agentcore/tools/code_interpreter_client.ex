defmodule BedrockAgentcore.Tools.CodeInterpreter do
  @moduledoc "High-level client for AgentCore Code Interpreter operations."

  alias BedrockAgentcore.Aws.Client, as: AwsClient

  @default_identifier "aws.codeinterpreter.v1"
  @default_timeout 900

  @type t :: %__MODULE__{
          region: String.t(),
          integration_source: String.t() | nil,
          aws_opts: keyword(),
          identifier: String.t() | nil,
          session_id: String.t() | nil,
          file_descriptions: map()
        }

  defstruct [
    :region,
    :integration_source,
    aws_opts: [],
    identifier: nil,
    session_id: nil,
    file_descriptions: %{}
  ]

  @spec new(String.t(), keyword()) :: t()
  def new(region, opts \\ []) do
    %__MODULE__{
      region: region,
      integration_source: Keyword.get(opts, :integration_source),
      aws_opts: Keyword.drop(opts, [:integration_source])
    }
  end

  @spec create_code_interpreter(t(), map()) :: {:ok, map()} | {:error, term()}
  def create_code_interpreter(%__MODULE__{} = client, params) when is_map(params) do
    AwsClient.invoke(:create_code_interpreter, params, request_opts(client))
  end

  @spec create_code_interpreter(t(), String.t(), String.t(), keyword()) ::
          {:ok, map()} | {:error, term()}
  def create_code_interpreter(%__MODULE__{} = client, name, execution_role_arn, opts) do
    params =
      %{
        "name" => name,
        "executionRoleArn" => execution_role_arn,
        "networkConfiguration" =>
          Keyword.get(opts, :network_configuration, %{"networkMode" => "PUBLIC"})
      }
      |> maybe_put("description", Keyword.get(opts, :description))
      |> maybe_put("tags", Keyword.get(opts, :tags))
      |> maybe_put("clientToken", Keyword.get(opts, :client_token))

    create_code_interpreter(client, params)
  end

  @spec delete_code_interpreter(t(), String.t(), keyword()) :: {:ok, map()} | {:error, term()}
  def delete_code_interpreter(%__MODULE__{} = client, interpreter_id, opts \\ []) do
    AwsClient.invoke(
      :delete_code_interpreter,
      %{"codeInterpreterId" => interpreter_id, "clientToken" => Keyword.get(opts, :client_token)},
      request_opts(client)
    )
  end

  @spec get_code_interpreter(t(), String.t()) :: {:ok, map()} | {:error, term()}
  def get_code_interpreter(%__MODULE__{} = client, interpreter_id) do
    AwsClient.invoke(
      :get_code_interpreter,
      %{"codeInterpreterId" => interpreter_id},
      request_opts(client)
    )
  end

  @spec list_code_interpreters(t(), keyword()) :: {:ok, map()} | {:error, term()}
  def list_code_interpreters(%__MODULE__{} = client, opts \\ []) do
    params =
      %{}
      |> maybe_put("type", Keyword.get(opts, :interpreter_type))
      |> maybe_put("maxResults", Keyword.get(opts, :max_results, 10))
      |> maybe_put("nextToken", Keyword.get(opts, :next_token))

    AwsClient.invoke(:list_code_interpreters, params, request_opts(client))
  end

  @spec start(t(), keyword()) :: {:ok, t()} | {:error, term()}
  def start(%__MODULE__{} = client, opts \\ []) do
    params = %{
      "codeInterpreterIdentifier" => Keyword.get(opts, :identifier, @default_identifier),
      "name" => Keyword.get(opts, :name, "code-session-#{short_id()}"),
      "sessionTimeoutSeconds" => Keyword.get(opts, :session_timeout_seconds, @default_timeout)
    }

    with {:ok, response} <-
           AwsClient.invoke(:start_code_interpreter_session, params, request_opts(client)) do
      {:ok,
       %{
         client
         | identifier:
             response["codeInterpreterIdentifier"] || params["codeInterpreterIdentifier"],
           session_id: response["sessionId"]
       }}
    end
  end

  @spec stop(t()) :: {:ok, t()} | {:error, term()}
  def stop(%__MODULE__{identifier: nil, session_id: nil} = client), do: {:ok, client}

  def stop(%__MODULE__{} = client) do
    params = %{"codeInterpreterIdentifier" => client.identifier, "sessionId" => client.session_id}

    with {:ok, _response} <-
           AwsClient.invoke(:stop_code_interpreter_session, params, request_opts(client)) do
      {:ok, %{client | identifier: nil, session_id: nil}}
    end
  end

  @spec get_session(t(), keyword()) :: {:ok, map()} | {:error, term()}
  def get_session(%__MODULE__{} = client, opts \\ []) do
    with {:ok, {interpreter_id, session_id}} <- resolve_session_ids(client, opts) do
      AwsClient.invoke(
        :get_code_interpreter_session,
        %{"codeInterpreterIdentifier" => interpreter_id, "sessionId" => session_id},
        request_opts(client)
      )
    end
  end

  @spec list_sessions(t(), keyword()) :: {:ok, map()} | {:error, term()}
  def list_sessions(%__MODULE__{} = client, opts \\ []) do
    interpreter_id = Keyword.get(opts, :interpreter_id, client.identifier)

    if is_nil(interpreter_id) do
      {:error, :missing_interpreter_id}
    else
      params =
        %{
          "codeInterpreterIdentifier" => interpreter_id,
          "maxResults" => Keyword.get(opts, :max_results, 10)
        }
        |> maybe_put("status", Keyword.get(opts, :status))
        |> maybe_put("nextToken", Keyword.get(opts, :next_token))

      AwsClient.invoke(:list_code_interpreter_sessions, params, request_opts(client))
    end
  end

  @spec invoke(t(), String.t(), map()) :: {:ok, {map(), t()}} | {:error, term()}
  def invoke(%__MODULE__{} = client, method, params \\ %{}) do
    with {:ok, client} <- ensure_started(client) do
      request = %{
        "codeInterpreterIdentifier" => client.identifier,
        "sessionId" => client.session_id,
        "name" => method,
        "arguments" => params
      }

      case AwsClient.invoke(:invoke_code_interpreter, request, request_opts(client)) do
        {:ok, response} -> {:ok, {response, client}}
        error -> error
      end
    end
  end

  @spec upload_file(t(), String.t(), String.t() | binary(), String.t()) ::
          {:ok, {map(), t()}} | {:error, term()}
  def upload_file(%__MODULE__{} = client, path, content, description \\ "") do
    cond do
      String.starts_with?(path, "/") ->
        {:error, :absolute_path_not_allowed}

      true ->
        file_content =
          case content do
            binary when is_binary(binary) ->
              if String.valid?(binary) do
                %{"path" => path, "text" => binary}
              else
                %{"path" => path, "blob" => Base.encode64(binary)}
              end
          end

        with {:ok, {result, started_client}} <-
               invoke(client, "writeFiles", %{"content" => [file_content]}) do
          updated_client =
            if description == "" do
              started_client
            else
              %{
                started_client
                | file_descriptions: Map.put(started_client.file_descriptions, path, description)
              }
            end

          {:ok, {result, updated_client}}
        end
    end
  end

  @spec upload_files(t(), [map()]) :: {:ok, {map(), t()}} | {:error, term()}
  def upload_files(%__MODULE__{} = client, files) when is_list(files) do
    content =
      Enum.map(files, fn file_spec ->
        path = Map.fetch!(file_spec, :path)
        file_content = Map.fetch!(file_spec, :content)

        cond do
          String.starts_with?(path, "/") ->
            raise ArgumentError, "Path must be relative, got: #{path}"

          is_binary(file_content) ->
            if String.valid?(file_content) do
              %{"path" => path, "text" => file_content}
            else
              %{"path" => path, "blob" => Base.encode64(file_content)}
            end

          true ->
            %{"path" => path, "text" => to_string(file_content)}
        end
      end)

    invoke(client, "writeFiles", %{"content" => content})
  rescue
    error in [KeyError, ArgumentError] ->
      {:error, error}
  end

  @spec install_packages(t(), [String.t()], keyword()) :: {:ok, {map(), t()}} | {:error, term()}
  def install_packages(%__MODULE__{} = client, packages, opts \\ []) do
    with true <- is_list(packages) and packages != [],
         :ok <- validate_packages(packages) do
      command =
        [
          "pip install",
          if(Keyword.get(opts, :upgrade, false), do: "--upgrade", else: nil),
          Enum.join(packages, " ")
        ]
        |> Enum.reject(&is_nil/1)
        |> Enum.join(" ")

      invoke(client, "executeCommand", %{"command" => command})
    else
      false -> {:error, :packages_required}
      {:error, _} = error -> error
    end
  end

  @spec download_file(t(), String.t()) :: {:ok, {String.t() | binary(), t()}} | {:error, term()}
  def download_file(%__MODULE__{} = client, path) do
    with {:ok, {result, started_client}} <- invoke(client, "readFiles", %{"paths" => [path]}),
         {:ok, content} <- extract_first_file(result) do
      {:ok, {content, started_client}}
    else
      {:error, :file_not_found} -> {:error, {:file_not_found, path}}
      error -> error
    end
  end

  @spec download_files(t(), [String.t()]) :: {:ok, {map(), t()}} | {:error, term()}
  def download_files(%__MODULE__{} = client, paths) do
    with {:ok, {result, started_client}} <- invoke(client, "readFiles", %{"paths" => paths}) do
      {:ok, {extract_all_files(result), started_client}}
    end
  end

  @spec execute_code(t(), String.t(), keyword()) :: {:ok, {map(), t()}} | {:error, term()}
  def execute_code(%__MODULE__{} = client, code, opts \\ []) do
    language = Keyword.get(opts, :language, "python")

    if language in ["python", "javascript", "typescript"] do
      invoke(client, "executeCode", %{
        "code" => code,
        "language" => language,
        "clearContext" => Keyword.get(opts, :clear_context, false)
      })
    else
      {:error, :invalid_language}
    end
  end

  @spec execute_command(t(), String.t()) :: {:ok, {map(), t()}} | {:error, term()}
  def execute_command(%__MODULE__{} = client, command) do
    invoke(client, "executeCommand", %{"command" => command})
  end

  @spec clear_context(t()) :: {:ok, {map(), t()}} | {:error, term()}
  def clear_context(%__MODULE__{} = client) do
    execute_code(client, "# Context cleared", clear_context: true)
  end

  @spec with_code_session(t(), keyword(), (t() -> term())) :: {:ok, term()} | {:error, term()}
  def with_code_session(%__MODULE__{} = client, opts \\ [], fun) when is_function(fun, 1) do
    with {:ok, started_client} <- start(client, opts) do
      result = fun.(started_client)
      _ = stop(started_client)
      {:ok, result}
    end
  end

  defp ensure_started(%__MODULE__{identifier: nil} = client), do: start(client)
  defp ensure_started(%__MODULE__{session_id: nil} = client), do: start(client)
  defp ensure_started(client), do: {:ok, client}

  defp resolve_session_ids(client, opts) do
    interpreter_id = Keyword.get(opts, :interpreter_id, client.identifier)
    session_id = Keyword.get(opts, :session_id, client.session_id)

    if is_nil(interpreter_id) or is_nil(session_id) do
      {:error, :missing_interpreter_or_session_id}
    else
      {:ok, {interpreter_id, session_id}}
    end
  end

  defp extract_first_file(result) do
    result
    |> extract_all_files()
    |> Map.values()
    |> case do
      [first | _] -> {:ok, first}
      [] -> {:error, :file_not_found}
    end
  end

  defp extract_all_files(result) do
    stream = Map.get(result, "stream", [])

    Enum.reduce(stream, %{}, fn event, acc ->
      event
      |> Map.get("result", %{})
      |> Map.get("content", [])
      |> Enum.reduce(acc, fn content_item, inner_acc ->
        case content_item do
          %{"type" => "resource", "resource" => resource} ->
            path = resource |> Map.get("uri", "") |> String.replace_prefix("file://", "")

            cond do
              Map.has_key?(resource, "text") ->
                Map.put(inner_acc, path, resource["text"])

              Map.has_key?(resource, "blob") ->
                Map.put(inner_acc, path, decode_blob(resource["blob"]))

              true ->
                inner_acc
            end

          _ ->
            inner_acc
        end
      end)
    end)
  end

  defp decode_blob(blob) do
    raw = Base.decode64!(blob)
    if String.valid?(raw), do: raw, else: raw
  rescue
    _ -> blob
  end

  defp validate_packages(packages) do
    if Enum.any?(packages, fn pkg -> String.contains?(pkg, [";", "&", "|", "`", "$"]) end) do
      {:error, :invalid_package_name}
    else
      :ok
    end
  end

  defp request_opts(%__MODULE__{} = client) do
    client.aws_opts
    |> Keyword.put_new(:region, client.region)
    |> Keyword.put_new(:integration_source, client.integration_source)
  end

  defp short_id do
    :crypto.strong_rand_bytes(4)
    |> Base.encode16(case: :lower)
  end

  defp maybe_put(map, _key, nil), do: map
  defp maybe_put(map, key, value), do: Map.put(map, key, value)
end
