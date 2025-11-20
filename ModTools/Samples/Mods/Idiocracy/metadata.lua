return PlaceObj('ModDef', {
	'title', "Idiocracy",
	'description', 'This mod adds a new Mission Sponsor - "Idiocracy", supplemented with a new Colony Logo.\r\nUnder "Idiocracy" all colonists have the Idiot trait, there is no Sponsor research and no technologies are unlocked at start.',
	'image', "SteamPreviewImage.png",
	'last_changes', "Bump version",
	'id', "T3nvN7H",
	'author', "Haemimont Games",
	'version', 35,
	'lua_revision', 350453,
	'saved_with_revision', 374610,
	'has_data', true,
	'saved', 1751389077,
	'affected_resources', {
		PlaceObj('ModResourcePreset', {
			'Class', "MissionLogoPreset",
			'Id', "IdiotLogo",
			'ClassDisplayName', "Mission Logo",
		}),
		PlaceObj('ModResourcePreset', {
			'Class', "MissionSponsorPreset",
			'Id', "Idiocracy",
			'ClassDisplayName', "Mission Sponsor",
		}),
	},
	'pops_desktop_uuid', "13c04f79-625d-423a-8415-f71d05274a76",
	'pops_any_uuid', "66c06639-2b9e-4ab6-842c-265b6acc3b58",
	'TagMissionSponsors', true,
	'TagColonyLogos', true,
})