extends RefCounted

const CLASS_NAMES := ["Guerreiro", "Ninja", "Bruxo", "Mago"]

const WEAPONS := {
	"Guerreiro": ["Espada de uma mão", "Espada de duas mãos"],
	"Ninja": ["Adagas", "Arco"],
	"Bruxo": ["Espada"],
	"Mago": ["Leque", "Cajado"],
}

const DOCTRINES := {
	"Guerreiro": ["Corpo / Lâmina de Sangue", "Tanque / Bastião"],
	"Ninja": ["Sombra", "Caçador"],
	"Bruxo": ["Fogo", "Armas / Magia Bruta"],
	"Mago": ["Chamas & Gelo", "Trovão & Tempestade"],
}

const FORMATION_SKILLS := {
	"Guerreiro": [
		["Aura de Lâmina", "Corpo de Aço", "Fúria Agressiva"],
		["Aura de Defesa", "Escudo Milenar", "Espada Perfurante"],
	],
	"Ninja": [
		["Manto de Névoa", "Lâmina Oculta", "Golpe da Nuca"],
		["Olho da Mata", "Aljava Envenenada", "Rajada de Precisão"],
	],
	"Bruxo": [
		["Chama das Sombras", "Evocar Elemental", "Manto Sobrenatural"],
		["Lâmina Sombria", "Aura Negra", "Terror da Mata"],
	],
	"Mago": [
		["Chama Crítica", "Manto de Geada e Espelhos", "Alvorada Gélida"],
		["Fúria do Zênite", "Vento Cortante", "Juízo do Trovão"],
	],
}

const SHARED_SKILLS := {
	"Guerreiro": ["Redemoinho de Lâmina", "Rajada do Juramento", "Avanço do Caçador", "Estocada Quebra-Osso", "Queda da Serra", "Pulso de Rocha"],
	"Ninja": ["Passo Fantasma", "Nuvem de Cinzas", "Punhalada / Estocada Surpresa", "Flecha de Amarração", "Véu da Mata", "Acrobacia Mortal"],
	"Bruxo": ["Palmo de Energia", "Ciclone Sombrio", "Dissipar Magia", "Espinho de Cinza", "Fissura Profana", "Espiral do Abismo"],
	"Mago": ["Talismã Arremessado", "Orbe de Brasa", "Selo de Cura", "Coluna de Cinzas", "Chicote de Descarga", "Rajada do Zênite"],
}

const REFINE_CHANCES := [95, 90, 82, 75, 65, 55, 45, 35, 25, 15]
const REFINE_COSTS := [20, 35, 60, 100, 160, 250, 400, 650, 1000, 1600]

const REGIONS := [
	{
		"name": "Campos da Aurora",
		"levels": Vector2i(1, 5),
		"commons": ["Lobo-do-Campo", "Javali de Casca", "Besouro-de-Brasa", "Saqueador Novato", "Corvo de Espinhos"],
		"subbosses": ["Lobo Alfa da Aurora", "Xamã do Campo", "Javali Ancião"],
		"bosses": ["Guardião da Pedra Antiga", "Rei dos Saqueadores"],
		"common_material": "Lasca de Ferro",
		"intermediate_material": "Resina Espessa",
		"rare_material": "Núcleo de Casca",
		"color": Color(0.30, 0.52, 0.25),
	},
	{
		"name": "Várzea e Rios de Junco",
		"levels": Vector2i(6, 10),
		"commons": ["Jacaré-de-Papo-Amarelo", "Sapo-Cururu Venenoso", "Piranha-Anfíbia", "Ariranha Feroz", "Atirador do Juncal"],
		"subbosses": ["Capivara-Anciã do Brejo", "Boitatá-Jovem", "Líder dos Barqueiros"],
		"bosses": ["Rei do Brejo", "Guardião do Dique do Junco"],
		"common_material": "Minério Bruto",
		"intermediate_material": "Couro Curtido",
		"rare_material": "Presa de Matilha",
		"color": Color(0.22, 0.43, 0.33),
	},
	{
		"name": "Mata Atlântica",
		"levels": Vector2i(11, 15),
		"commons": ["Jaguatirica de Emboscada", "Anta Blindada", "Aranha-Caranguejeira", "Lacraia-Gigante", "Atirador de Zarabatana"],
		"subbosses": ["Onça-Pintada Alfa", "Caipora da Mata", "Xamã das Raízes"],
		"bosses": ["Onça-Ancestral das Pedras", "Guardião das Bromélias"],
		"common_material": "Fragmento de Bronze",
		"intermediate_material": "Escama Rígida",
		"rare_material": "Selo da Serra",
		"color": Color(0.13, 0.36, 0.24),
	},
	{
		"name": "Caatinga de Cinzas",
		"levels": Vector2i(16, 20),
		"commons": ["Escorpião-de-Brasa", "Cascavel-de-Vidro", "Saqueador do Sertão", "Atirador de Pedra-Quente", "Cão-das-Cinzas"],
		"subbosses": ["Coronel Espectral", "Mula-de-Brasa", "Guardião do Mandacaru Negro"],
		"bosses": ["Senhor das Cinzas", "Juiz do Portão do Açude"],
		"common_material": "Minério Refinado",
		"intermediate_material": "Pó de Brasa",
		"rare_material": "Essência Sombria",
		"color": Color(0.48, 0.32, 0.20),
	},
	{
		"name": "Litoral Ancestral",
		"levels": Vector2i(21, 25),
		"commons": ["Caranguejo-de-Ferro", "Siri-Navalha", "Ave de Resina", "Espectro de Naufrágio", "Atirador de Arpão"],
		"subbosses": ["Guardião de Coral", "Mãe-d'Água do Recife", "Capitão das Marés"],
		"bosses": ["Leviatã do Costão", "Onça-Pintada Soberana"],
		"common_material": "Liga do Abismo",
		"intermediate_material": "Coral Petrificado",
		"rare_material": "Garra Soberana",
		"color": Color(0.18, 0.38, 0.48),
	},
]


static func get_region_index(world_z: float) -> int:
	var index := int(floor((360.0 - world_z) / 144.0))
	return clampi(index, 0, REGIONS.size() - 1)


static func get_skill_names(class_name_key: String, doctrine_index: int, shared_slots: Array) -> Array[String]:
	var result: Array[String] = []
	for skill_name in FORMATION_SKILLS[class_name_key][doctrine_index]:
		result.append(skill_name)
	for shared_index in shared_slots:
		result.append(SHARED_SKILLS[class_name_key][int(shared_index)])
	return result
