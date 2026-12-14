@{
    # Errors and warnings fail CI; informational findings are not checked.
    Severity     = @('Error', 'Warning')

    # Naming and cmdlet-style rules that do not fit these standalone installer and hook scripts:
    # - WriteHost: the installers print progress to the console on purpose.
    # - ShouldProcess: internal script helpers, not cmdlets that take -WhatIf.
    # - SingularNouns / ApprovedVerbs: renaming existing helpers gains nothing here.
    ExcludeRules = @(
        'PSAvoidUsingWriteHost',
        'PSUseShouldProcessForStateChangingFunctions',
        'PSUseSingularNouns',
        'PSUseApprovedVerbs'
    )
}
