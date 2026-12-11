// Comprehensive Fallback & Seed Data for Citizen and Authority Applications (Database-Ready)

export const TALUKAS_CONFIG = [
  { id: 'ratnagiri', name: 'Ratnagiri', lat: 16.99, long: 73.30, river_basin: 'Bhatye / Kajali Basin' },
  { id: 'chiplun', name: 'Chiplun', lat: 17.53, long: 73.52, river_basin: 'Vashishti River Basin' },
  { id: 'khed', name: 'Khed', lat: 17.72, long: 73.39, river_basin: 'Jagbudi River Basin' },
  { id: 'sangameshwar', name: 'Sangameshwar', lat: 17.19, long: 73.58, river_basin: 'Shastri / Sonvi Basin' },
  { id: 'lanja', name: 'Lanja', lat: 16.84, long: 73.55, river_basin: 'Muchkundi Basin' },
  { id: 'rajapur', name: 'Rajapur', lat: 16.65, long: 73.51, river_basin: 'Kodavali Basin' },
  { id: 'guhagar', name: 'Guhagar', lat: 17.48, long: 73.19, river_basin: 'Coastal Lowlands' },
  { id: 'dapoli', name: 'Dapoli', lat: 17.75, long: 73.18, river_basin: 'Jog River Basin' },
  { id: 'mandangad', name: 'Mandangad', lat: 17.98, long: 73.25, river_basin: 'Savitri Estuary' }
];

export const AUTHORITIES_LIST = [
  {
    id: 'AUTH-DIST-001',
    name: 'Ratnagiri District Emergency Operations Center',
    role: 'DISTRICT_AUTHORITY',
    talukaId: null,
    designation: 'District Disaster Management Officer (DDMO)',
    jurisdiction: 'Entire Ratnagiri District (All 9 Talukas)'
  },
  {
    id: 'AUTH-CHP-001',
    name: 'Chiplun Taluka Emergency Operations',
    role: 'TALUKA_AUTHORITY',
    talukaId: 'chiplun',
    designation: 'Tehsildar & Incident Commander - Chiplun',
    jurisdiction: 'Chiplun Taluka'
  },
  {
    id: 'AUTH-KHD-001',
    name: 'Khed Taluka Emergency Operations',
    role: 'TALUKA_AUTHORITY',
    talukaId: 'khed',
    designation: 'Tehsildar & Incident Commander - Khed',
    jurisdiction: 'Khed Taluka'
  },
  {
    id: 'AUTH-SNG-001',
    name: 'Sangameshwar Taluka Emergency Operations',
    role: 'TALUKA_AUTHORITY',
    talukaId: 'sangameshwar',
    designation: 'Tehsildar & Incident Commander - Sangameshwar',
    jurisdiction: 'Sangameshwar Taluka'
  },
  {
    id: 'AUTH-RTN-001',
    name: 'Ratnagiri Taluka Emergency Operations',
    role: 'TALUKA_AUTHORITY',
    talukaId: 'ratnagiri',
    designation: 'Tehsildar & Incident Commander - Ratnagiri',
    jurisdiction: 'Ratnagiri Taluka'
  },
  {
    id: 'AUTH-GHG-001',
    name: 'Guhagar Taluka Emergency Operations',
    role: 'TALUKA_AUTHORITY',
    talukaId: 'guhagar',
    designation: 'Tehsildar & Incident Commander - Guhagar',
    jurisdiction: 'Guhagar Taluka'
  },
  {
    id: 'AUTH-DAP-001',
    name: 'Dapoli Taluka Emergency Operations',
    role: 'TALUKA_AUTHORITY',
    talukaId: 'dapoli',
    designation: 'Tehsildar & Incident Commander - Dapoli',
    jurisdiction: 'Dapoli Taluka'
  },
  {
    id: 'AUTH-MND-001',
    name: 'Mandangad Taluka Emergency Operations',
    role: 'TALUKA_AUTHORITY',
    talukaId: 'mandangad',
    designation: 'Tehsildar & Incident Commander - Mandangad',
    jurisdiction: 'Mandangad Taluka'
  },
  {
    id: 'AUTH-LNJ-001',
    name: 'Lanja Taluka Emergency Operations',
    role: 'TALUKA_AUTHORITY',
    talukaId: 'lanja',
    designation: 'Tehsildar & Incident Commander - Lanja',
    jurisdiction: 'Lanja Taluka'
  },
  {
    id: 'AUTH-RJP-001',
    name: 'Rajapur Taluka Emergency Operations',
    role: 'TALUKA_AUTHORITY',
    talukaId: 'rajapur',
    designation: 'Tehsildar & Incident Commander - Rajapur',
    jurisdiction: 'Rajapur Taluka'
  }
];

export const INITIAL_ALERTS = [];

export const INITIAL_SHELTERS = [
  {
    id: "SHL-01",
    talukaId: "chiplun",
    taluka: "Chiplun",
    name: "Chiplun High School Flood Relief Center",
    type: "Educational Complex / Shelter",
    lat: 17.534,
    long: 73.528,
    elevation_meters: 38,
    capacity: 250,
    total_capacity: 250,
    occupied_beds: 164,
    available_beds: 86,
    status: "ACTIVE",
    has_medical: true,
    has_food_water: true,
    has_power_backup: true,
    emergency_contact: "Dr. Pradeep Sawant (+91 94220 54321)",
    contact: "Dr. Pradeep Sawant (+91 94220 54321)",
    address: "Opp. Shivaji Nagar Ground, Chiplun",
    facilities: ["Medical First Aid", "Drinking Water", "Community Kitchen", "Power Generator"]
  },
  {
    id: "SHL-02",
    talukaId: "khed",
    taluka: "Khed",
    name: "Khed Government Polytechnic Relief Camp",
    type: "Technical Institute Shelter",
    lat: 17.725,
    long: 73.402,
    elevation_meters: 45,
    capacity: 300,
    total_capacity: 300,
    occupied_beds: 95,
    available_beds: 205,
    status: "ACTIVE",
    has_medical: true,
    has_food_water: true,
    has_power_backup: true,
    emergency_contact: "Mr. Sachin Kadam (+91 98231 11234)",
    contact: "Mr. Sachin Kadam (+91 98231 11234)",
    address: "NH-66 Bypass Road, Khed",
    facilities: ["Emergency Beds", "Food Ration", "Generator", "Ambulance Stationed"]
  },
  {
    id: "SHL-03",
    talukaId: "ratnagiri",
    taluka: "Ratnagiri",
    name: "Ratnagiri Municipal Indoor Stadium Shelter",
    type: "Civic Sports Arena",
    lat: 16.995,
    long: 73.310,
    elevation_meters: 52,
    capacity: 400,
    total_capacity: 400,
    occupied_beds: 120,
    available_beds: 280,
    status: "ACTIVE",
    has_medical: true,
    has_food_water: true,
    has_power_backup: true,
    emergency_contact: "Mrs. Sunita Joshi (+91 94200 98765)",
    contact: "Mrs. Sunita Joshi (+91 94200 98765)",
    address: "Civil Hospital Road, Ratnagiri",
    facilities: ["Multi-Purpose Hall", "Medical Ward", "Sanitation Block", "High Elevation"]
  },
  {
    id: "SHL-04",
    talukaId: "sangameshwar",
    taluka: "Sangameshwar",
    name: "Sangameshwar High School Disaster Center",
    type: "School Shelter",
    lat: 17.198,
    long: 73.585,
    elevation_meters: 65,
    capacity: 180,
    total_capacity: 180,
    occupied_beds: 42,
    available_beds: 138,
    status: "ACTIVE",
    has_medical: false,
    has_food_water: true,
    has_power_backup: true,
    emergency_contact: "Mr. Vinay Ghag (+91 98810 44556)",
    contact: "Mr. Vinay Ghag (+91 98810 44556)",
    address: "Station Road, Sangameshwar",
    facilities: ["Elevated Ground", "Dry Food Ration", "Solar Lights"]
  },
  {
    id: "SHL-05",
    talukaId: "guhagar",
    taluka: "Guhagar",
    name: "Guhagar Coastal Multi-Purpose Cyclone Shelter",
    type: "Cyclone & Flood Safe Haven",
    lat: 17.485,
    long: 73.195,
    elevation_meters: 30,
    capacity: 200,
    total_capacity: 200,
    occupied_beds: 18,
    available_beds: 182,
    status: "ACTIVE",
    has_medical: true,
    has_food_water: true,
    has_power_backup: true,
    emergency_contact: "Mr. Anand Mayekar (+91 94033 66778)",
    contact: "Mr. Anand Mayekar (+91 94033 66778)",
    address: "Near Tehsil Office, Guhagar",
    facilities: ["Reinforced Concrete Structure", "Helipad Access", "Emergency Radio"]
  }
];

export const INITIAL_RESOURCE_TEAMS = [
  {
    id: "RES-01",
    name: "SDRF Battalion Unit Alpha",
    type: "Rescue Personnel",
    talukaId: "chiplun",
    current_taluka: "Chiplun",
    personnel: 28,
    boats: 4,
    equipment: "4 Rubber Inflatable Boats, Hydraulic Cutters, Satellite Phone",
    status: "DEPLOYED",
    status_label: "Deployed - Active Rescue",
    commander: "Insp. Rajesh Shinde (+91 98221 44332)",
    assigned_incident_id: "INC-CHP-01",
    assigned_by: "Chiplun Incident Commander"
  },
  {
    id: "RES-02",
    name: "NDRF 5th Battalion Unit Bravo",
    type: "Specialized Flood Rescue",
    talukaId: "khed",
    current_taluka: "Khed",
    personnel: 35,
    boats: 6,
    equipment: "6 Motorized Zodiac Boats, Medical Responders, Drone Surveillance",
    status: "ASSIGNED",
    status_label: "Pre-Positioned at Jagbudi Bridge",
    commander: "Assistant Cmdt. Vikram Patil (+91 98900 12345)",
    assigned_incident_id: "ALT-102",
    assigned_by: "District EOC"
  },
  {
    id: "RES-03",
    name: "District Mobile Emergency Medical Van",
    type: "Medical Support",
    talukaId: "chiplun",
    current_taluka: "Chiplun",
    personnel: 8,
    boats: 0,
    equipment: "Portable Oxygen, Anti-Venom, Trauma Kits, Generator",
    status: "ASSIGNED",
    status_label: "Stationed at Chiplun High School",
    commander: "Dr. Kavita Deshmukh (+91 94225 66778)",
    assigned_incident_id: "SHL-01",
    assigned_by: "District Medical Officer"
  },
  {
    id: "RES-04",
    name: "Civil Defense Volunteer Corps",
    type: "Food & Logistics",
    talukaId: "ratnagiri",
    current_taluka: "Ratnagiri",
    personnel: 45,
    boats: 2,
    equipment: "3 Food Distribution Trucks, 2 Water Tankers (10,000L)",
    status: "AVAILABLE",
    status_label: "Standby / Dispatch Ready",
    commander: "Mr. Mahesh Rane (+91 94211 77889)",
    assigned_incident_id: null,
    assigned_by: null
  }
];

export const INITIAL_SOS = [
  {
    id: "SOS-001",
    talukaId: "chiplun",
    taluka: "Chiplun",
    lat: 17.532,
    long: 73.524,
    victim_count: 4,
    water_level: "Waist-High (1.2m)",
    special_needs: "1 Elderly person with mobility issue, 1 Infant",
    contact_name: "Suresh G. Kadam",
    contact_phone: "+91 98223 45678",
    address_description: "House No 42, Near Vashishti River Ghat, Mirjoli Road",
    priority: "CRITICAL",
    status: "ACKNOWLEDGED",
    assigned_team_id: "RES-01",
    timestamp: new Date(Date.now() - 15 * 60000).toISOString(),
    notes: "SDRF Unit Alpha dispatched with boat"
  },
  {
    id: "SOS-002",
    talukaId: "khed",
    taluka: "Khed",
    lat: 17.723,
    long: 73.398,
    victim_count: 2,
    water_level: "Chest-High (1.6m)",
    special_needs: "Diabetic patient requiring insulin",
    contact_name: "Meena R. Salvi",
    contact_phone: "+91 94231 99887",
    address_description: "Shastri Chowk, Lowland building 2nd floor",
    priority: "CRITICAL",
    status: "PENDING",
    assigned_team_id: null,
    timestamp: new Date(Date.now() - 8 * 60000).toISOString(),
    notes: "Awaiting resource assignment"
  }
];

export const INITIAL_LOST_FOUND = [
  {
    id: "LF-001",
    talukaId: "chiplun",
    taluka: "Chiplun",
    title: "Rameshwar Pawar (Age 68)",
    category: "missing_person",
    location_details: "Last seen near Chiplun Main Market / Bus Stand during water rise at 2:00 PM",
    description: "Wearing white Nehru shirt and khaki trousers. Wears spectacles, walks with a cane. May be disoriented due to flooding.",
    contact_name: "Amit Pawar (Son)",
    contact_phone: "+91 98234 56789",
    photo_url: "https://images.unsplash.com/photo-1544717305-2782549b5136?w=400&q=80",
    status: "SEARCHING",
    lat: 17.531,
    long: 73.522,
    reported_at: new Date(Date.now() - 3 * 3600000).toISOString(),
    remarks: "SDRF patrol notified in Market Area"
  },
  {
    id: "LF-002",
    talukaId: "khed",
    taluka: "Khed",
    title: "Ananya Kulkarni (Age 11)",
    category: "missing_person",
    location_details: "Separated during school evacuation near Khed Market Bridge",
    description: "School uniform: Blue pinafore and white shirt. Carrying red school bag. Responds to the nickname 'Chinu'.",
    contact_name: "Sunita Kulkarni (Mother)",
    contact_phone: "+91 94220 88990",
    photo_url: "https://images.unsplash.com/photo-1517677208171-0bc6725a3e60?w=400&q=80",
    status: "SEARCHING",
    lat: 17.721,
    long: 73.395,
    reported_at: new Date(Date.now() - 5 * 3600000).toISOString(),
    remarks: "Child rescue desk coordinating with Khed High School"
  },
  {
    id: "LF-003",
    talukaId: "chiplun",
    taluka: "Chiplun",
    title: "Black Leather Waterproof Bag with Documents",
    category: "belonging",
    location_details: "Found near Chiplun Railway Overbridge safe platform",
    description: "Contains Aadhaar Cards for family of 4, bank passbooks (Bank of Maharashtra), and house registry papers under name 'Jadhav'. Safe at relief desk.",
    contact_name: "SDRF Relief Desk Chiplun",
    contact_phone: "02355-252028",
    photo_url: "https://images.unsplash.com/photo-1553062407-98eeb64c6a62?w=400&q=80",
    status: "FOUND",
    lat: 17.536,
    long: 73.526,
    reported_at: new Date(Date.now() - 7 * 3600000).toISOString(),
    remarks: "Kept in custody at Chiplun High School relief desk"
  },
  {
    id: "LF-004",
    talukaId: "ratnagiri",
    taluka: "Ratnagiri",
    title: "Golden Retriever Dog (Tag: Bruno)",
    category: "pet",
    location_details: "Found sheltered under petrol pump canopy, Shivaji Nagar, Ratnagiri",
    description: "Friendly golden dog wearing red nylon collar. Well-fed, safe from rain. Being fostered at shelter until owner claims.",
    contact_name: "Animal Rescue Volunteer Kiran",
    contact_phone: "+91 98812 34567",
    photo_url: "https://images.unsplash.com/photo-1552053831-71594a27632d?w=400&q=80",
    status: "FOUND",
    lat: 16.992,
    long: 73.305,
    reported_at: new Date(Date.now() - 9 * 3600000).toISOString(),
    remarks: "At Municipal Animal Shelter"
  }
];

export const INITIAL_DAMAGE_PHOTOS = [
  {
    id: "DMG-001",
    talukaId: "chiplun",
    taluka: "Chiplun",
    title: "Submerged Bypass Culvert on Guhagar Road",
    description: "3.5 ft water over bridge deck. Current too strong for light vehicles. NDRF boat deployed for evacuation.",
    severity: "Severe",
    status: "verified",
    submitted_by: "SDRF Unit Alpha Field Team",
    photo_url: "https://images.unsplash.com/photo-1547683905-f686c993aae5?w=600&q=80",
    lat: 17.525,
    long: 73.518,
    timestamp: new Date(Date.now() - 2 * 3600000).toISOString(),
    verified_by: "District Disaster Cell",
    auditRemarks: "Culvert blocked by debris; Road Closed Signage posted"
  },
  {
    id: "DMG-002",
    talukaId: "khed",
    taluka: "Khed",
    title: "Mudslide & Rockfall on Khed-Bharana Ghat Road",
    description: "Tree fallen across both lanes. Soil sludge blocking drainage channel. JCB excavator dispatched.",
    severity: "Moderate",
    status: "pending_review",
    submitted_by: "Citizen Reporter (M. Shinde)",
    photo_url: "https://images.unsplash.com/photo-1516214104703-d870798883c5?w=600&q=80",
    lat: 17.712,
    long: 73.415,
    timestamp: new Date(Date.now() - 45 * 60000).toISOString(),
    verified_by: null,
    auditRemarks: null
  },
  {
    id: "DMG-003",
    talukaId: "sangameshwar",
    taluka: "Sangameshwar",
    title: "Retaining Wall Collapse along Shastri Riverbank",
    description: "25m masonry wall damaged by torrent. Three nearby huts evacuated as precaution.",
    severity: "Severe",
    status: "verified",
    submitted_by: "ZP Field Inspector",
    photo_url: "https://images.unsplash.com/photo-1519817650390-64a93db51149?w=600&q=80",
    lat: 17.195,
    long: 73.582,
    timestamp: new Date(Date.now() - 4 * 3600000).toISOString(),
    verified_by: "District Disaster Cell",
    auditRemarks: "Relief camp relocation completed"
  }
];

export const SIMULATION_PRESETS = {
  Chiplun: {
    0: {
      time_step: "T+0 (Current)",
      water_rise_meters: 0.6,
      inundation_radius_km: 1.2,
      total_impacted_population: 6500,
      affected_villages: [{ name: "Chiplun Market Basin", pop: 6500, risk_at: 0 }],
      polygon_coords: [
        [17.545, 73.516],
        [17.552, 73.546],
        [17.520, 73.552],
        [17.510, 73.513]
      ],
      recommended_action: "High Alert & Monitor River Gauges"
    },
    3: {
      time_step: "T+3h (+3 Hours)",
      water_rise_meters: 1.5,
      inundation_radius_km: 2.7,
      total_impacted_population: 14100,
      affected_villages: [
        { name: "Chiplun Market Basin", pop: 6500, risk_at: 0 },
        { name: "Kavathe Village", pop: 3200, risk_at: 3 },
        { name: "Mirjoli Lowlands", pop: 4400, risk_at: 3 }
      ],
      polygon_coords: [
        [17.558, 73.504],
        [17.567, 73.558],
        [17.510, 73.565],
        [17.498, 73.501]
      ],
      recommended_action: "Evacuate Low-Lying Wards to Elevated Shelters"
    },
    6: {
      time_step: "T+6h (+6 Hours)",
      water_rise_meters: 2.4,
      inundation_radius_km: 4.2,
      total_impacted_population: 18000,
      affected_villages: [
        { name: "Chiplun Market Basin", pop: 6500, risk_at: 0 },
        { name: "Kavathe Village", pop: 3200, risk_at: 3 },
        { name: "Mirjoli Lowlands", pop: 4400, risk_at: 3 },
        { name: "Dhamandevi Riverside", pop: 2100, risk_at: 6 },
        { name: "Alore Outskirts", pop: 1800, risk_at: 6 }
      ],
      polygon_coords: [
        [17.572, 73.490],
        [17.585, 73.575],
        [17.495, 73.582],
        [17.482, 73.488]
      ],
      recommended_action: "Full Evacuation; Deploy Inflatable Boats to Cut-Off Pockets"
    }
  }
};
