defmodule BedrockAgentcore.Tools.Config do
  @moduledoc "Configuration helpers for Browser and Code Interpreter clients."

  defmodule VpcConfig do
    @enforce_keys [:security_groups, :subnets]
    defstruct [:security_groups, :subnets]

    @spec to_map(t()) :: map()
    def to_map(%__MODULE__{} = config) do
      %{"securityGroups" => config.security_groups, "subnets" => config.subnets}
    end

    @type t :: %__MODULE__{security_groups: [String.t()], subnets: [String.t()]}
  end

  defmodule NetworkConfiguration do
    @enforce_keys [:network_mode]
    defstruct network_mode: "PUBLIC", vpc_config: nil

    @type t :: %__MODULE__{network_mode: String.t(), vpc_config: VpcConfig.t() | nil}

    @spec public() :: t()
    def public, do: %__MODULE__{network_mode: "PUBLIC"}

    @spec vpc([String.t()], [String.t()]) :: t()
    def vpc(security_groups, subnets) do
      %__MODULE__{
        network_mode: "VPC",
        vpc_config: %VpcConfig{security_groups: security_groups, subnets: subnets}
      }
    end

    @spec to_map(t()) :: map()
    def to_map(%__MODULE__{network_mode: "PUBLIC"}) do
      %{"networkMode" => "PUBLIC"}
    end

    def to_map(%__MODULE__{network_mode: "VPC", vpc_config: %VpcConfig{} = vpc_config}) do
      %{"networkMode" => "VPC", "vpcConfig" => VpcConfig.to_map(vpc_config)}
    end

    def to_map(%__MODULE__{network_mode: mode}) do
      raise ArgumentError, "network_mode must be PUBLIC or VPC, got: #{inspect(mode)}"
    end
  end

  defmodule S3Location do
    @enforce_keys [:bucket]
    defstruct [:bucket, :key_prefix]

    @type t :: %__MODULE__{bucket: String.t(), key_prefix: String.t() | nil}

    @spec to_map(t()) :: map()
    def to_map(%__MODULE__{} = location) do
      %{"bucket" => location.bucket}
      |> maybe_put("keyPrefix", location.key_prefix)
    end

    defp maybe_put(map, _key, nil), do: map
    defp maybe_put(map, key, value), do: Map.put(map, key, value)
  end

  defmodule RecordingConfiguration do
    defstruct enabled: true, s3_location: nil

    @type t :: %__MODULE__{enabled: boolean(), s3_location: S3Location.t() | nil}

    @spec disabled() :: t()
    def disabled, do: %__MODULE__{enabled: false}

    @spec enabled_with_location(String.t(), String.t() | nil) :: t()
    def enabled_with_location(bucket, key_prefix \\ nil) do
      %__MODULE__{enabled: true, s3_location: %S3Location{bucket: bucket, key_prefix: key_prefix}}
    end

    @spec to_map(t()) :: map()
    def to_map(%__MODULE__{} = config) do
      %{"enabled" => config.enabled}
      |> maybe_put_location(config.s3_location)
    end

    defp maybe_put_location(map, nil), do: map

    defp maybe_put_location(map, location),
      do: Map.put(map, "s3Location", S3Location.to_map(location))
  end

  defmodule BrowserSigningConfiguration do
    defstruct enabled: true

    @type t :: %__MODULE__{enabled: boolean()}

    @spec enabled_config() :: t()
    def enabled_config, do: %__MODULE__{enabled: true}

    @spec disabled_config() :: t()
    def disabled_config, do: %__MODULE__{enabled: false}

    @spec to_map(t()) :: map()
    def to_map(%__MODULE__{} = config), do: %{"enabled" => config.enabled}
  end

  defmodule ViewportConfiguration do
    @enforce_keys [:width, :height]
    defstruct [:width, :height]

    @type t :: %__MODULE__{width: pos_integer(), height: pos_integer()}

    def desktop_hd, do: %__MODULE__{width: 1920, height: 1080}
    def desktop_4k, do: %__MODULE__{width: 3840, height: 2160}
    def laptop, do: %__MODULE__{width: 1366, height: 768}
    def tablet, do: %__MODULE__{width: 768, height: 1024}
    def mobile, do: %__MODULE__{width: 375, height: 667}

    @spec to_map(t()) :: map()
    def to_map(%__MODULE__{} = viewport),
      do: %{"width" => viewport.width, "height" => viewport.height}
  end

  defmodule BrowserConfiguration do
    @enforce_keys [:name, :execution_role_arn, :network_configuration]
    defstruct [
      :name,
      :execution_role_arn,
      :network_configuration,
      :description,
      :recording,
      :browser_signing,
      tags: %{}
    ]

    @type t :: %__MODULE__{
            name: String.t(),
            execution_role_arn: String.t(),
            network_configuration: NetworkConfiguration.t(),
            description: String.t() | nil,
            recording: RecordingConfiguration.t() | nil,
            browser_signing: BrowserSigningConfiguration.t() | nil,
            tags: map()
          }

    @spec to_map(t()) :: map()
    def to_map(%__MODULE__{} = config) do
      %{
        "name" => config.name,
        "executionRoleArn" => config.execution_role_arn,
        "networkConfiguration" => NetworkConfiguration.to_map(config.network_configuration)
      }
      |> maybe_put("description", config.description)
      |> maybe_put_struct("recording", config.recording, RecordingConfiguration)
      |> maybe_put_struct("browserSigning", config.browser_signing, BrowserSigningConfiguration)
      |> maybe_put("tags", empty_to_nil(config.tags))
    end

    defp maybe_put(map, _key, nil), do: map
    defp maybe_put(map, key, value), do: Map.put(map, key, value)

    defp maybe_put_struct(map, _key, nil, _module), do: map
    defp maybe_put_struct(map, key, value, module), do: Map.put(map, key, module.to_map(value))

    defp empty_to_nil(map) when map in [%{}, []], do: nil
    defp empty_to_nil(map), do: map
  end

  defmodule CodeInterpreterConfiguration do
    @enforce_keys [:name, :execution_role_arn, :network_configuration]
    defstruct [:name, :execution_role_arn, :network_configuration, :description, tags: %{}]

    @type t :: %__MODULE__{
            name: String.t(),
            execution_role_arn: String.t(),
            network_configuration: NetworkConfiguration.t(),
            description: String.t() | nil,
            tags: map()
          }

    @spec to_map(t()) :: map()
    def to_map(%__MODULE__{} = config) do
      %{
        "name" => config.name,
        "executionRoleArn" => config.execution_role_arn,
        "networkConfiguration" => NetworkConfiguration.to_map(config.network_configuration)
      }
      |> maybe_put("description", config.description)
      |> maybe_put("tags", empty_to_nil(config.tags))
    end

    defp maybe_put(map, _key, nil), do: map
    defp maybe_put(map, key, value), do: Map.put(map, key, value)

    defp empty_to_nil(map) when map in [%{}, []], do: nil
    defp empty_to_nil(map), do: map
  end

  @spec create_browser_config(keyword()) :: BrowserConfiguration.t()
  def create_browser_config(opts) do
    name = Keyword.fetch!(opts, :name)
    execution_role_arn = Keyword.fetch!(opts, :execution_role_arn)
    enable_web_bot_auth = Keyword.get(opts, :enable_web_bot_auth, false)
    enable_recording = Keyword.get(opts, :enable_recording, false)

    network_configuration =
      if Keyword.get(opts, :use_vpc, false) do
        NetworkConfiguration.vpc(
          Keyword.fetch!(opts, :security_groups),
          Keyword.fetch!(opts, :subnets)
        )
      else
        NetworkConfiguration.public()
      end

    recording =
      if enable_recording do
        RecordingConfiguration.enabled_with_location(
          Keyword.fetch!(opts, :recording_bucket),
          Keyword.get(opts, :recording_prefix)
        )
      end

    browser_signing = if enable_web_bot_auth, do: BrowserSigningConfiguration.enabled_config()

    %BrowserConfiguration{
      name: name,
      execution_role_arn: execution_role_arn,
      network_configuration: network_configuration,
      description: Keyword.get(opts, :description),
      recording: recording,
      browser_signing: browser_signing,
      tags: Keyword.get(opts, :tags, %{})
    }
  end
end
