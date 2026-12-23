-- ============================================================================
-- 003_seed.sql — Dados de referência (idiomas, moedas, países, categorias,
-- posições publicitárias, planos). NÃO cria anúncios, usuários ou artigos.
-- ============================================================================

insert into public.languages (code, name, sort_order) values
  ('pt','Português',1), ('en','English',2), ('es','Español',3)
on conflict (code) do nothing;

insert into public.currencies (code, name, symbol, decimals) values
  ('USD','US Dollar','$',2), ('EUR','Euro','€',2), ('BRL','Real Brasileiro','R$',2),
  ('GBP','British Pound','£',2), ('ARS','Peso Argentino','$',2), ('MXN','Peso Mexicano','$',2),
  ('CLP','Peso Chileno','$',0), ('COP','Peso Colombiano','$',0), ('PEN','Sol Peruano','S/',2),
  ('CAD','Canadian Dollar','$',2), ('AUD','Australian Dollar','$',2), ('JPY','Japanese Yen','¥',0),
  ('CHF','Swiss Franc','CHF',2), ('AOA','Kwanza','Kz',2), ('MZN','Metical','MT',2)
on conflict (code) do nothing;

insert into public.countries (code, name, dial_code, currency_code, sort_order) values
  ('BR','Brasil','+55','BRL',1), ('PT','Portugal','+351','EUR',2), ('US','United States','+1','USD',3),
  ('ES','España','+34','EUR',4), ('MX','México','+52','MXN',5), ('AR','Argentina','+54','ARS',6),
  ('CL','Chile','+56','CLP',7), ('CO','Colombia','+57','COP',8), ('PE','Perú','+51','PEN',9),
  ('GB','United Kingdom','+44','GBP',10), ('CA','Canada','+1','CAD',11), ('AU','Australia','+61','AUD',12),
  ('AO','Angola','+244','AOA',13), ('MZ','Moçambique','+258','MZN',14), ('CH','Schweiz','+41','CHF',15),
  ('JP','日本','+81','JPY',16), ('FR','France','+33','EUR',17), ('DE','Deutschland','+49','EUR',18),
  ('IT','Italia','+39','EUR',19), ('ZA','South Africa','+27','USD',20)
on conflict (code) do nothing;

insert into public.exchange_rates (base_code, quote_code, rate, source) values
  ('USD','EUR',0.92,'fixo-inicial'), ('USD','BRL',5.40,'fixo-inicial'), ('USD','GBP',0.79,'fixo-inicial'),
  ('USD','ARS',1010.00,'fixo-inicial'), ('USD','MXN',17.10,'fixo-inicial'), ('USD','CLP',940.00,'fixo-inicial'),
  ('USD','COP',4100.00,'fixo-inicial'), ('USD','PEN',3.75,'fixo-inicial'), ('USD','CAD',1.37,'fixo-inicial'),
  ('USD','AUD',1.52,'fixo-inicial'), ('USD','JPY',150.00,'fixo-inicial'), ('USD','CHF',0.88,'fixo-inicial'),
  ('USD','AOA',830.00,'fixo-inicial'), ('USD','MZN',63.50,'fixo-inicial'), ('EUR','BRL',5.85,'fixo-inicial'),
  ('EUR','USD',1.08,'fixo-inicial'), ('BRL','USD',0.185,'fixo-inicial'), ('BRL','EUR',0.171,'fixo-inicial')
on conflict (base_code, quote_code) do update set rate = excluded.rate, source = excluded.source, fetched_at = now();

-- ----------------------------------------------------------------------------
-- Categorias e subcategorias (nomes nos 3 idiomas)
-- ----------------------------------------------------------------------------
insert into public.categories (slug, name, description, icon, listing_type, sort_order) values
  ('vehicles', '{"pt":"Veículos","en":"Vehicles","es":"Vehículos"}', '{"pt":"Carros, motos, caminhões e peças","en":"Cars, motorcycles, trucks and parts","es":"Coches, motos, camiones y piezas"}', 'car', 'vehicle', 1),
  ('real-estate', '{"pt":"Imóveis","en":"Real Estate","es":"Inmuebles"}', '{"pt":"Casas, apartamentos, terrenos e aluguéis","en":"Houses, apartments, land and rentals","es":"Casas, apartamentos, terrenos y alquileres"}', 'home', 'property', 2),
  ('electronics', '{"pt":"Eletrônicos","en":"Electronics","es":"Electrónica"}', '{"pt":"Celulares, informática e eletrônicos","en":"Phones, computers and electronics","es":"Móviles, informática y electrónica"}', 'device', 'item', 3),
  ('home-garden', '{"pt":"Casa e Jardim","en":"Home & Garden","es":"Hogar y Jardín"}', '{"pt":"Móveis, eletrodomésticos e decoração","en":"Furniture, appliances and decor","es":"Muebles, electrodomésticos y decoración"}', 'sofa', 'item', 4),
  ('fashion', '{"pt":"Moda e Beleza","en":"Fashion & Beauty","es":"Moda y Belleza"}', '{"pt":"Roupas, acessórios e cosméticos","en":"Clothing, accessories and cosmetics","es":"Ropa, accesorios y cosméticos"}', 'shirt', 'item', 5),
  ('services', '{"pt":"Serviços","en":"Services","es":"Servicios"}', '{"pt":"Serviços profissionais e domésticos","en":"Professional and household services","es":"Servicios profesionales y domésticos"}', 'tools', 'service', 6),
  ('jobs', '{"pt":"Empregos","en":"Jobs","es":"Empleos"}', '{"pt":"Vagas e oportunidades profissionais","en":"Job vacancies and professional opportunities","es":"Vacantes y oportunidades profesionales"}', 'briefcase', 'job', 7),
  ('business', '{"pt":"Negócios e Equipamentos","en":"Business & Equipment","es":"Negocios y Equipos"}', '{"pt":"Máquinas, ferramentas e equipamento comercial","en":"Machinery, tools and commercial equipment","es":"Maquinaria, herramientas y equipos comerciales"}', 'factory', 'item', 8),
  ('sports', '{"pt":"Esportes e Lazer","en":"Sports & Leisure","es":"Deportes y Ocio"}', '{"pt":"Equipamentos, bicicletas e atividades","en":"Gear, bicycles and outdoor activities","es":"Equipos, bicicletas y actividades"}', 'bike', 'item', 9),
  ('events', '{"pt":"Eventos e Ingressos","en":"Events & Tickets","es":"Eventos y Entradas"}', '{"pt":"Shows, conferências e experiências","en":"Shows, conferences and experiences","es":"Conciertos, conferencias y experiencias"}', 'ticket', 'event', 10),
  ('agriculture', '{"pt":"Agro e Animal","en":"Farm & Animals","es":"Agro y Animales"}', '{"pt":"Produtos agrícolas, animais e máquinas","en":"Farm produce, livestock and machinery","es":"Productos agrícolas, animales y maquinaria"}', 'leaf', 'item', 11)
on conflict (slug) do nothing;

insert into public.subcategories (category_id, slug, name, filter_schema)
select c.id, v.slug, v.name::jsonb, v.fs::jsonb
from (values
  ('vehicles','cars','{"pt":"Carros","en":"Cars","es":"Coches"}','[{"key":"brand","label":{"pt":"Marca","en":"Brand","es":"Marca"},"type":"text"},{"key":"model","label":{"pt":"Modelo","en":"Model","es":"Modelo"},"type":"text"},{"key":"year","label":{"pt":"Ano","en":"Year","es":"Año"},"type":"number"},{"key":"km","label":{"pt":"Quilometragem","en":"Mileage","es":"Kilometraje"},"type":"number"},{"key":"fuel","label":{"pt":"Combustível","en":"Fuel","es":"Combustible"},"type":"select","options":["gasoline","diesel","electric","hybrid","other"]}]'),
  ('vehicles','motorcycles','{"pt":"Motos","en":"Motorcycles","es":"Motos"}','[{"key":"brand","label":{"pt":"Marca","en":"Brand","es":"Marca"},"type":"text"},{"key":"cc","label":{"pt":"Cilindrada","en":"Displacement","es":"Cilindrada"},"type":"number"}]'),
  ('vehicles','trucks','{"pt":"Caminhões e Utilitários","en":"Trucks & Vans","es":"Camiones y Utilitarios"}','[{"key":"brand","label":{"pt":"Marca","en":"Brand","es":"Marca"},"type":"text"},{"key":"km","label":{"pt":"Quilometragem","en":"Mileage","es":"Kilometraje"},"type":"number"}]'),
  ('vehicles','parts','{"pt":"Peças e Acessórios","en":"Parts & Accessories","es":"Piezas y Accesorios"}','[{"key":"part_type","label":{"pt":"Tipo de peça","en":"Part type","es":"Tipo de pieza"},"type":"text"}]'),
  ('real-estate','apartments','{"pt":"Apartamentos","en":"Apartments","es":"Apartamentos"}','[{"key":"bedrooms","label":{"pt":"Quartos","en":"Bedrooms","es":"Habitaciones"},"type":"number"},{"key":"bathrooms","label":{"pt":"Banheiros","en":"Bathrooms","es":"Baños"},"type":"number"},{"key":"area_m2","label":{"pt":"Área (m²)","en":"Area (m²)","es":"Área (m²)"},"type":"number"},{"key":"garage","label":{"pt":"Vagas","en":"Parking spaces","es":"Plazas de garaje"},"type":"number"},{"key":"transaction","label":{"pt":"Operação","en":"Transaction","es":"Operación"},"type":"select","options":["sale","rent"]}]'),
  ('real-estate','houses','{"pt":"Casas","en":"Houses","es":"Casas"}','[{"key":"bedrooms","label":{"pt":"Quartos","en":"Bedrooms","es":"Habitaciones"},"type":"number"},{"key":"area_m2","label":{"pt":"Área (m²)","en":"Area (m²)","es":"Área (m²)"},"type":"number"},{"key":"transaction","label":{"pt":"Operação","en":"Transaction","es":"Operación"},"type":"select","options":["sale","rent"]}]'),
  ('real-estate','land','{"pt":"Terrenos","en":"Land","es":"Terrenos"}','[{"key":"area_m2","label":{"pt":"Área (m²)","en":"Area (m²)","es":"Área (m²)"},"type":"number"}]'),
  ('real-estate','commercial','{"pt":"Imóveis Comerciais","en":"Commercial Property","es":"Inmuebles Comerciales"}','[{"key":"area_m2","label":{"pt":"Área (m²)","en":"Area (m²)","es":"Área (m²)"},"type":"number"}]'),
  ('electronics','phones','{"pt":"Celulares e Smartphones","en":"Phones & Smartphones","es":"Móviles y Smartphones"}','[{"key":"brand","label":{"pt":"Marca","en":"Brand","es":"Marca"},"type":"text"},{"key":"storage_gb","label":{"pt":"Armazenamento (GB)","en":"Storage (GB)","es":"Almacenamiento (GB)"},"type":"number"}]'),
  ('electronics','computers','{"pt":"Computadores e Notebooks","en":"Computers & Laptops","es":"Ordenadores y Portátiles"}','[{"key":"brand","label":{"pt":"Marca","en":"Brand","es":"Marca"},"type":"text"},{"key":"ram_gb","label":{"pt":"Memória RAM (GB)","en":"RAM (GB)","es":"RAM (GB)"},"type":"number"},{"key":"storage_gb","label":{"pt":"Armazenamento (GB)","en":"Storage (GB)","es":"Almacenamiento (GB)"},"type":"number"}]'),
  ('electronics','tv-audio','{"pt":"TV, Áudio e Vídeo","en":"TV, Audio & Video","es":"TV, Audio y Vídeo"}','[{"key":"brand","label":{"pt":"Marca","en":"Brand","es":"Marca"},"type":"text"}]'),
  ('electronics','consoles','{"pt":"Consoles e Games","en":"Consoles & Games","es":"Consolas y Juegos"}','[{"key":"platform","label":{"pt":"Plataforma","en":"Platform","es":"Plataforma"},"type":"text"}]'),
  ('home-garden','furniture','{"pt":"Móveis","en":"Furniture","es":"Muebles"}','[{"key":"material","label":{"pt":"Material","en":"Material","es":"Material"},"type":"text"}]'),
  ('home-garden','appliances','{"pt":"Eletrodomésticos","en":"Appliances","es":"Electrodomésticos"}','[{"key":"brand","label":{"pt":"Marca","en":"Brand","es":"Marca"},"type":"text"}]'),
  ('home-garden','decor','{"pt":"Decoração","en":"Decor","es":"Decoración"}','[{"key":"style","label":{"pt":"Estilo","en":"Style","es":"Estilo"},"type":"text"}]'),
  ('fashion','clothing','{"pt":"Roupas","en":"Clothing","es":"Ropa"}','[{"key":"size","label":{"pt":"Tamanho","en":"Size","es":"Talla"},"type":"text"},{"key":"gender","label":{"pt":"Género","en":"Gender","es":"Género"},"type":"select","options":["men","women","unisex","kids"]}]'),
  ('fashion','accessories','{"pt":"Acessórios","en":"Accessories","es":"Accesorios"}','[{"key":"brand","label":{"pt":"Marca","en":"Brand","es":"Marca"},"type":"text"}]'),
  ('fashion','beauty','{"pt":"Beleza e Cosméticos","en":"Beauty & Cosmetics","es":"Belleza y Cosméticos"}','[{"key":"brand","label":{"pt":"Marca","en":"Brand","es":"Marca"},"type":"text"}]'),
  ('services','home-services','{"pt":"Serviços Domésticos","en":"Home Services","es":"Servicios del Hogar"}','[{"key":"coverage","label":{"pt":"Área de cobertura","en":"Coverage area","es":"Área de cobertura"},"type":"text"}]'),
  ('services','professional','{"pt":"Serviços Profissionais","en":"Professional Services","es":"Servicios Profesionales"}','[{"key":"coverage","label":{"pt":"Área de cobertura","en":"Coverage area","es":"Área de cobertura"},"type":"text"}]'),
  ('services','repairs','{"pt":"Reparos e Manutenção","en":"Repairs & Maintenance","es":"Reparaciones y Mantenimiento"}','[{"key":"coverage","label":{"pt":"Área de cobertura","en":"Coverage area","es":"Área de cobertura"},"type":"text"}]'),
  ('jobs','full-time','{"pt":"Tempo Integral","en":"Full-time","es":"Tiempo Completo"}','[{"key":"company","label":{"pt":"Empresa","en":"Company","es":"Empresa"},"type":"text"},{"key":"remote","label":{"pt":"Remoto","en":"Remote","es":"Remoto"},"type":"select","options":["yes","no","hybrid"]}]'),
  ('jobs','part-time','{"pt":"Meio Período","en":"Part-time","es":"Medio Tiempo"}','[{"key":"company","label":{"pt":"Empresa","en":"Company","es":"Empresa"},"type":"text"}]'),
  ('jobs','freelance','{"pt":"Autônomo","en":"Freelance","es":"Autónomo"}','[{"key":"company","label":{"pt":"Empresa","en":"Company","es":"Empresa"},"type":"text"}]'),
  ('business','machinery','{"pt":"Máquinas e Equipamentos","en":"Machinery & Equipment","es":"Maquinaria y Equipos"}','[{"key":"brand","label":{"pt":"Marca","en":"Brand","es":"Marca"},"type":"text"},{"key":"year","label":{"pt":"Ano","en":"Year","es":"Año"},"type":"number"}]'),
  ('business','tools','{"pt":"Ferramentas","en":"Tools","es":"Herramientas"}','[{"key":"brand","label":{"pt":"Marca","en":"Brand","es":"Marca"},"type":"text"}]'),
  ('business','office','{"pt":"Equipamento de Escritório","en":"Office Equipment","es":"Equipos de Oficina"}','[{"key":"brand","label":{"pt":"Marca","en":"Brand","es":"Marca"},"type":"text"}]'),
  ('sports','bikes','{"pt":"Bicicletas","en":"Bicycles","es":"Bicicletas"}','[{"key":"brand","label":{"pt":"Marca","en":"Brand","es":"Marca"},"type":"text"},{"key":"wheel_size","label":{"pt":"Aro","en":"Wheel size","es":"Rodada"},"type":"text"}]'),
  ('sports','fitness','{"pt":"Fitness","en":"Fitness","es":"Fitness"}','[{"key":"brand","label":{"pt":"Marca","en":"Brand","es":"Marca"},"type":"text"}]'),
  ('sports','outdoor','{"pt":"Atividades ao Ar Livre","en":"Outdoor","es":"Aire Libre"}','[{"key":"activity","label":{"pt":"Atividade","en":"Activity","es":"Actividad"},"type":"text"}]'),
  ('events','concerts','{"pt":"Shows e Concertos","en":"Concerts","es":"Conciertos"}','[{"key":"date","label":{"pt":"Data","en":"Date","es":"Fecha"},"type":"text"},{"key":"venue","label":{"pt":"Local","en":"Venue","es":"Lugar"},"type":"text"}]'),
  ('events','conferences','{"pt":"Conferências","en":"Conferences","es":"Conferencias"}','[{"key":"date","label":{"pt":"Data","en":"Date","es":"Fecha"},"type":"text"},{"key":"venue","label":{"pt":"Local","en":"Venue","es":"Lugar"},"type":"text"}]'),
  ('agriculture','livestock','{"pt":"Animais","en":"Livestock","es":"Animales"}','[{"key":"breed","label":{"pt":"Raça","en":"Breed","es":"Raza"},"type":"text"},{"key":"age","label":{"pt":"Idade","en":"Age","es":"Edad"},"type":"text"}]'),
  ('agriculture','produce','{"pt":"Produtos Agrícolas","en":"Farm Produce","es":"Productos Agrícolas"}','[{"key":"harvest","label":{"pt":"Safra","en":"Harvest","es":"Cosecha"},"type":"text"}]'),
  ('agriculture','machinery','{"pt":"Máquinas Agrícolas","en":"Farm Machinery","es":"Maquinaria Agrícola"}','[{"key":"brand","label":{"pt":"Marca","en":"Brand","es":"Marca"},"type":"text"}]')
) as v(cat_slug, slug, name, fs)
join public.categories c on c.slug = v.cat_slug
on conflict (category_id, slug) do update set name = excluded.name, filter_schema = excluded.filter_schema;

-- ----------------------------------------------------------------------------
-- Posições publicitárias
-- ----------------------------------------------------------------------------
insert into public.ad_placements (slug, name, format, width, height, base_cpm) values
  ('home_top','Home — banner superior','banner',970,250,8.0000),
  ('home_mid','Home — bloco nativo','native',null,null,5.0000),
  ('listing_sidebar','Anúncio — barra lateral','sidebar',300,600,6.0000),
  ('in_feed','Listagem — in-feed','in_feed',null,null,4.0000),
  ('articles_sidebar','Artigo — barra lateral','sidebar',300,250,5.0000)
on conflict (slug) do nothing;

-- ----------------------------------------------------------------------------
-- Planos de assinatura (preços de referência, editáveis no painel admin)
-- ----------------------------------------------------------------------------
insert into public.subscription_plans (slug, name, description, audience, price_monthly, price_yearly, currency, listing_limit, featured_credits, features, sort_order) values
  ('free', '{"pt":"Gratuito","en":"Free","es":"Gratuito"}', '{"pt":"Para começar a vender","en":"To start selling","es":"Para empezar a vender"}', 'seller', 0, 0, 'USD', 5, 0, '["5 anúncios ativos","Busca e filtros","Mensagens"]', 1),
  ('seller_plus', '{"pt":"Vendedor Plus","en":"Seller Plus","es":"Vendedor Plus"}', '{"pt":"Mais anúncios e destaque","en":"More listings and promotion","es":"Más anuncios y destaque"}', 'seller', 19.90, 199.00, 'USD', 50, 2, '["50 anúncios ativos","2 destaques por mês","Estatísticas de visualizações"]', 2),
  ('seller_pro', '{"pt":"Vendedor Pro","en":"Seller Pro","es":"Vendedor Pro"}', '{"pt":"Para vendedores profissionais","en":"For professional sellers","es":"Para vendedores profesionales"}', 'seller', 49.90, 499.00, 'USD', 300, 10, '["300 anúncios ativos","10 destaques por mês","Prioridade na moderação","Estatísticas avançadas"]', 3),
  ('business', '{"pt":"Empresarial","en":"Business","es":"Empresarial"}', '{"pt":"Para empresas e anunciantes","en":"For companies and advertisers","es":"Para empresas y anunciantes"}', 'business', 149.00, 1490.00, 'USD', null, 30, '["Anúncios ilimitados","30 destaques por mês","Acesso ao painel de anunciante","Suporte prioritário","Relatórios de campanhas"]', 4)
on conflict (slug) do nothing;

insert into public.article_categories (slug, name, sort_order) values
  ('market-trends','{"pt":"Tendências de Mercado","en":"Market Trends","es":"Tendencias de Mercado"}',1),
  ('buying-guides','{"pt":"Guias de Compra","en":"Buying Guides","es":"Guías de Compra"}',2),
  ('selling-tips','{"pt":"Dicas para Vendedores","en":"Seller Tips","es":"Consejos para Vendedores"}',3),
  ('business','{"pt":"Negócios","en":"Business","es":"Negocios"}',4)
on conflict (slug) do nothing;
