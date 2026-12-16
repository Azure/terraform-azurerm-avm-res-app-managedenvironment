# The AzAPI provider replaces the environment when the value of a `replace_triggers_refs` path differs
# between the state and the plan. Mocked providers skip that comparison, so these runs check the paths
# themselves: none may read the workload profile list, which changes whenever a profile is added or
# removed, and the switch to or from a Consumption-only environment must still be compared.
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
    condition     = !anytrue([for ref in azapi_resource.this.replace_triggers_refs : strcontains(ref, "workloadProfiles[") || strcontains(ref, "workloadProfileType")])
    error_message = "No replacement trigger may read the workload profiles, or adding or removing a profile replaces the environment."
  }
  assert {
    condition     = contains(azapi_resource.this.replace_triggers_refs, "properties.workloadProfiles != `null`")
    error_message = "Switching between a Consumption-only environment and a workload profiles environment should still replace the environment."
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
    condition     = !anytrue([for ref in azapi_resource.this.replace_triggers_refs : strcontains(ref, "workloadProfiles[") || strcontains(ref, "workloadProfileType")])
    error_message = "No replacement trigger may read the workload profiles, or adding or removing a profile replaces the environment."
  }
}
