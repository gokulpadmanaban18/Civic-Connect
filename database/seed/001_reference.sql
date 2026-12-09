insert into roles (id, name) values (1,'citizen'),(2,'admin'),(3,'department'),(4,'volunteer')
on conflict do nothing;

insert into districts (name_en, name_ta, aliases) values
('Ariyalur','அரியலூர்','{}'),('Chengalpattu','செங்கல்பட்டு','{Chengalpet}'),('Chennai','சென்னை','{}'),
('Coimbatore','கோயம்புத்தூர்','{}'),('Cuddalore','கடலூர்','{}'),('Dharmapuri','தருமபுரி','{}'),
('Dindigul','திண்டுக்கல்','{}'),('Erode','ஈரோடு','{}'),('Kallakurichi','கள்ளக்குறிச்சி','{}'),
('Kancheepuram','காஞ்சிபுரம்','{Kanchipuram}'),('Kanniyakumari','கன்னியாகுமரி','{Kanyakumari}'),
('Karur','கரூர்','{}'),('Krishnagiri','கிருஷ்ணகிரி','{}'),('Madurai','மதுரை','{}'),
('Mayiladuthurai','மயிலாடுதுறை','{}'),('Nagapattinam','நாகப்பட்டினம்','{}'),('Namakkal','நாமக்கல்','{}'),
('Nilgiris','நீலகிரி','{"The Nilgiris"}'),('Perambalur','பெரம்பலூர்','{}'),('Pudukkottai','புதுக்கோட்டை','{}'),
('Ramanathapuram','இராமநாதபுரம்','{}'),('Ranipet','இராணிப்பேட்டை','{Ranipettai}'),('Salem','சேலம்','{}'),
('Sivaganga','சிவகங்கை','{Sivagangai}'),('Tenkasi','தென்காசி','{}'),('Thanjavur','தஞ்சாவூர்','{}'),
('Theni','தேனி','{}'),('Thoothukudi','தூத்துக்குடி','{Thoothukkudi,Tuticorin}'),
('Tiruchirappalli','திருச்சிராப்பள்ளி','{Trichy}'),('Tirunelveli','திருநெல்வேலி','{}'),
('Tirupathur','திருப்பத்தூர்','{Tirupattur}'),('Tiruppur','திருப்பூர்','{}'),
('Tiruvallur','திருவள்ளூர்','{Thiruvallur}'),('Tiruvannamalai','திருவண்ணாமலை','{}'),
('Tiruvarur','திருவாரூர்','{Thiruvarur}'),('Vellore','வேலூர்','{}'),
('Viluppuram','விழுப்புரம்','{Villupuram}'),('Virudhunagar','விருதுநகர்','{}')
on conflict (name_en) do nothing;

insert into problem_categories (slug, name_en, name_ta) values
('roads','Road damage and potholes','சாலை சேதம் மற்றும் பள்ளங்கள்'),
('water','Drinking water shortage','குடிநீர் தட்டுப்பாடு'),
('garbage','Garbage and sanitation','குப்பை மற்றும் சுகாதாரம்'),
('drainage','Drainage and sewage','வடிகால் மற்றும் கழிவுநீர்'),
('electricity','Electricity problems','மின்சார பிரச்சினைகள்'),
('streetlights','Streetlight failures','தெருவிளக்கு பழுது'),
('transport','Public transport','பொதுப் போக்குவரத்து'),
('pollution','Environmental pollution','சுற்றுச்சூழல் மாசு'),
('infrastructure','Public infrastructure','பொது உள்கட்டமைப்பு'),
('other','Other societal challenges','பிற சமூகச் சவால்கள்')
on conflict (slug) do nothing;
