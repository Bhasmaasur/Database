/// The icons that are offered, with words to find them by. Any other can be typed in.
const emojiGroups = <(String, String)>[
  (
    'Things',
    '📄 page document|📝 note memo write|📒 notebook ledger|📓 journal|📔 diary|📕 book red|📗 book green|📘 book blue|'
        '📙 book orange|📚 books library study|📖 open book read|🔖 bookmark|📎 clip attachment|📌 pin|📍 place pin|📋 clipboard list|'
        '📁 folder|🗂️ dividers index|🗃️ card box archive|🗄️ cabinet files|📦 package box|📮 mail post|✉️ letter mail|📬 mailbox|'
        '📅 calendar date|📆 calendar|🗓️ calendar plan|⏰ alarm clock|⏳ hourglass time|⌚ watch|🔔 bell reminder|📣 megaphone news|'
        '💡 idea bulb|🔦 torch light|🔍 search|🔑 key|🔒 lock private|🛡️ shield safe|⚙️ settings gear|🔧 wrench repair|🔨 hammer|🧰 toolbox|'
        '💼 briefcase work job|🧳 luggage travel|🎒 school bag|👓 glasses|💻 laptop computer|🖥️ desktop|📱 phone|⌨️ keyboard|🖨️ printer|'
        '📷 camera photo|🎥 film camera|📺 tv|📻 radio|🎧 headphones music|🎤 microphone|💰 money bag|💵 dollars cash|💳 card bank|🧾 receipt bill|'
        '💎 diamond|📈 chart growth|📉 chart fall|📊 bars statistics|🧮 abacus maths|✏️ pencil|🖊️ pen|🖌️ brush paint|🎨 palette art design|'
        '✂️ scissors|📐 ruler|🧪 test science|🔬 microscope science|🔭 telescope|💊 medicine pill|🩺 doctor health|🧬 dna|🧹 broom clean|🛒 shopping cart|🎁 gift present|🕯️ candle',
  ),
  (
    'Faces',
    '😀 happy smile|😃 smile|😄 laugh|😁 grin|😊 blush|🙂 smile|😉 wink|😍 love eyes|🥰 love|😘 kiss|😎 cool|🤩 star eyes|'
        '🥳 party|🤔 think|🤓 nerd study|🧐 monocle|😴 sleep|😌 calm|😇 angel|🤗 hug|🤫 quiet secret|😅 sweat|😂 tears laugh|🙃 upside|'
        '😮 surprise|😢 sad|😭 cry|😡 angry|🤯 mind blown|🥺 please|😱 scream|🤒 ill sick|🤠 cowboy|👻 ghost|🤖 robot|👽 alien|'
        '👋 wave hello|👍 good yes|👎 bad no|👏 clap|🙌 hands up|🙏 pray thanks namaste|🤝 handshake deal|💪 strong gym|✌️ peace|🤞 luck|👀 eyes look|🧠 brain mind|'
        '👶 baby|👦 boy|👧 girl|👨 man|👩 woman|👴 grandfather|👵 grandmother|👪 family|👥 people team|👑 crown|🎓 graduate study|💍 ring wedding',
  ),
  (
    'Nature',
    '🌱 seedling grow|🌿 herb|🍀 clover luck|🌵 cactus|🌴 palm|🌳 tree|🌲 pine|🍁 leaf autumn|🌸 blossom|🌺 hibiscus|🌻 sunflower|🌹 rose|🌷 tulip|💐 flowers|'
        '🌍 world earth|🌙 moon night|⭐ star|🌟 star glow|✨ sparkles|⚡ lightning fast|🔥 fire|💧 water drop|🌊 wave sea|☀️ sun|⛅ cloud sun|🌧️ rain|❄️ snow|🌈 rainbow|'
        '🐶 dog|🐱 cat|🐭 mouse|🐰 rabbit|🦊 fox|🐻 bear|🐼 panda|🐯 tiger|🦁 lion|🐮 cow|🐷 pig|🐵 monkey|🐔 chicken|🐧 penguin|🐦 bird|🦉 owl|🦋 butterfly|🐝 bee|🐞 ladybird|🐢 turtle|🐍 snake|🐬 dolphin|🐳 whale|🐘 elephant|🦚 peacock|🐴 horse|🐪 camel',
  ),
  (
    'Food',
    '🍎 apple|🍊 orange|🍋 lemon|🍌 banana|🍉 melon|🍇 grapes|🍓 strawberry|🥭 mango|🍍 pineapple|🥥 coconut|🍅 tomato|🥑 avocado|🥕 carrot|🌽 corn|🌶️ chili|🥦 broccoli|'
        '🍞 bread|🧀 cheese|🥚 egg|🍚 rice|🍛 curry|🍜 noodles|🍕 pizza|🍔 burger|🌮 taco|🥗 salad|🍲 soup pot|🍿 popcorn|🍰 cake|🎂 birthday cake|🍫 chocolate|🍪 cookie|🍦 ice cream|'
        '☕ coffee|🍵 tea|🥛 milk|🧃 juice|🍽️ plate recipe|👨‍🍳 cook recipe|🔪 knife',
  ),
  (
    'Places',
    '🏠 home house|🏡 garden home|🏢 office|🏫 school|🏥 hospital|🏦 bank|🏪 shop|🏨 hotel|🏭 factory|🏛️ museum government|🛕 temple|🕌 mosque|⛪ church|🗼 tower|🏰 castle|🏖️ beach|🏕️ camping|⛰️ mountain|🏙️ city|🌉 bridge|🗺️ map|🧭 compass|'
        '✈️ plane flight travel|🚀 rocket start|🚗 car|🚕 taxi|🚌 bus|🚆 train|🚇 metro|🛵 scooter|🏍️ motorbike|🚲 bicycle|🚢 ship|⛵ boat|🚜 tractor farm|⛽ fuel|🚦 traffic|🛏️ bed|🛋️ sofa|🚿 shower|🔌 plug power',
  ),
  (
    'Fun',
    '⚽ football|🏏 cricket|🏀 basketball|🏸 badminton|🎾 tennis|🏐 volleyball|🏓 table tennis|🏒 hockey|🥊 boxing|🏋️ gym weights|🧘 yoga|🏃 run|🚴 cycling|🏊 swim|🎯 goal target|🏆 trophy win|🥇 medal first|🎮 game|🎲 dice|🧩 puzzle|♟️ chess|🃏 cards|'
        '🎬 film movie|🎵 music|🎸 guitar|🎹 piano|🥁 drum|🎭 theatre|🎪 circus|🎉 party celebrate|🎈 balloon|🎊 confetti|🎆 fireworks diwali|🪔 lamp diwali|🎄 christmas|🎃 halloween|🌙 eid moon|🪁 kite',
  ),
  (
    'Signs',
    '❤️ heart love|🧡 heart orange|💛 heart yellow|💚 heart green|💙 heart blue|💜 heart purple|🖤 heart black|💔 broken|✅ done check|☑️ check|✔️ tick|❌ no cross|⭕ circle|❗ important|❓ question|⚠️ warning|⛔ stop|🚫 forbidden|♻️ recycle|💯 hundred|'
        '🔴 red|🟠 orange|🟡 yellow|🟢 green|🔵 blue|🟣 purple|⚫ black|⚪ white|🟥 red square|🟦 blue square|🟩 green square|🔺 triangle|➕ plus|➖ minus|➡️ right|⬆️ up|⬇️ down|🔁 repeat|🔗 link|💬 speech chat|💭 thought|🏁 finish flag|🚩 flag|1️⃣ one|2️⃣ two|3️⃣ three|🆕 new|🆗 ok|🇮🇳 india flag',
  ),
];
