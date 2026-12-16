# The AzAPI provider replaces the environment when the value of a `replace_triggers_refs` path differs
# between the state and the plan. Mocked providers skip that comparison, so these runs check the paths
# themselves. Only two may read the workload profiles: whether there are any, because a Consumption-only
# environment cannot become a workload profiles environment, and the Dedicated GPU profiles, which Azure
# only accepts when the environment is created. Any other path that reads the list replaces the
# environment whenever a profile is added or removed.
mock_provider "azapi" {
  mock_data "azapi_client_config" {
    defaults = {
      subscription_id          = "00000000-0000-0000-0000-000000000000"
      subscription_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000"
      tenant_id                = "00000000-0000-0000-0000-000000000001"
    }
  }
}
mock_provider "time" {}

variables {
  enable_telemetry    = false
  location            = "swedencentral"
  name                = "cae-test"
  parent_id           = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test"
  resource_group_name = "rg-test"
}

run "consumption_profile_only" {
  command = plan

  variables {
    workload_profiles = [
      {
        name                  = "Consumption"
        workload_profile_type = "Consumption"
      },
    ]
  }

  assert {
    condition     = azapi_resource.this.body.properties.workloadProfiles == [{ name = "Consumption", workloadProfileType = "Consumption", minimumCount = null, maximumCount = null }]
    error_message = "The environment should have only the Consumption profile."
  }
  assert {
    condition = length(setsubtract(
      [for ref in azapi_resource.this.replace_triggers_refs : ref if strcontains(ref, "workloadProfile")],
      ["properties.workloadProfiles != `null`", "sort(properties.workloadProfiles[?starts_with(workloadProfileType, 'NC')].join(':', [name, workloadProfileType]))"],
    )) == 0
    error_message = "No other replacement trigger may read the workload profiles, or adding or removing a profile replaces the environment."
  }
  assert {
    condition     = contains(azapi_resource.this.replace_triggers_refs, "properties.workloadProfiles != `null`")
    error_message = "Switching between a Consumption-only environment and a workload profiles environment should still replace the environment."
  }
  assert {
    condition     = contains(azapi_resource.this.replace_triggers_refs, "sort(properties.workloadProfiles[?starts_with(workloadProfileType, 'NC')].join(':', [name, workloadProfileType]))")
    error_message = "Adding, removing or changing a Dedicated GPU profile should still replace the environment."
  }
}

run "dedicated_profile_added" {
  command = plan

  variables {
    workload_profiles = [
      {
        name                  = "Consumption"
        workload_profile_type = "Consumption"
      },
      {
        name                  = "D8"
        workload_profile_type = "D8"
        minimum_count         = 1
        maximum_count         = 3
      },
    ]
  }

  assert {
    condition     = length(azapi_resource.this.body.properties.workloadProfiles) == 2
    error_message = "The environment should have the D8 and Consumption profiles."
  }
  assert {
    condition = length(setsubtract(
      [for ref in azapi_resource.this.replace_triggers_refs : ref if strcontains(ref, "workloadProfile")],
      ["properties.workloadProfiles != `null`", "sort(properties.workloadProfiles[?starts_with(workloadProfileType, 'NC')].join(':', [name, workloadProfileType]))"],
    )) == 0
    error_message = "No other replacement trigger may read the workload profiles, or adding or removing a profile replaces the environment."
  }
}
